import BrowserCore
import Foundation
import WebKit

/// The main video on a page, as Lecture mode sees it.
public struct LectureVideoState: Equatable, Sendable {
    public var time: Double
    public var duration: Double
    public var isPaused: Bool
    public var rate: Double
    /// The video's title: YouTube's without " - YouTube", otherwise the page's.
    public var title: String
    /// YouTube is playing an ad in the video's place; `time` and `duration` are the ad's.
    public var isAd = false
}

/// Reads and steers a page's main video for Lecture mode: its time (for stamping notes), seeking (when you click
/// a stamp), speed, and transcript. Everything runs in Wisp's own content world, so the page can't see it; the
/// one exception is asking YouTube's own player which caption files it has, which only the page's world knows.
///
/// "Main video": the playing one, else the biggest on screen. Works with YouTube and any HTML5 `<video>`.
@MainActor
public enum LectureVideo {
    static let world = WKContentWorld.world(name: "wisp.lecture")

    /// Finds the main video; shared by every call below.
    static let pick = """
    const pickVideo = () => {
      let best = null, bestScore = -1;
      for (const video of document.querySelectorAll('video')) {
        const box = video.getBoundingClientRect();
        const score = Math.max(0, box.width) * Math.max(0, box.height) + (video.paused ? 0 : 1e9) + (video.readyState > 0 ? 1e6 : 0);
        if (score > bestScore) { best = video; bestScore = score; }
      }
      return best;
    };
    """

    static let stateScript = pick + """
    const video = pickVideo();
    if (!video) return null;
    let title = document.title || '';
    if (/(^|\\.)youtube\\.com$/.test(location.hostname)) {
      title = title.replace(/^\\(\\d+\\)\\s*/, '').replace(/\\s+-\\s+YouTube$/, '');
    }
    const ad = !!document.querySelector('#movie_player.ad-showing, .html5-video-player.ad-showing');
    return { time: video.currentTime || 0, duration: isFinite(video.duration) ? video.duration : 0,
             paused: video.paused, rate: video.playbackRate || 1, title, ad };
    """

    /// The main video's state, or nil when the page has no video.
    public static func state(in webView: WKWebView) async -> LectureVideoState? {
        guard let result = try? await webView.callAsyncJavaScript(stateScript, contentWorld: world) as? [String: Any] else { return nil }
        func number(_ key: String) -> Double { (result[key] as? NSNumber)?.doubleValue ?? 0 }
        return LectureVideoState(time: number("time"), duration: number("duration"),
                                 isPaused: (result["paused"] as? Bool) ?? true, rate: number("rate"),
                                 title: (result["title"] as? String) ?? webView.title ?? "",
                                 isAd: (result["ad"] as? Bool) ?? false)
    }

    /// Jumps the main video to `seconds`. Returns false when there's no video.
    @discardableResult
    public static func seek(to seconds: Double, in webView: WKWebView) async -> Bool {
        let script = pick + "const video = pickVideo(); if (!video) return false; video.currentTime = Math.max(0, seconds); return true;"
        let result = try? await webView.callAsyncJavaScript(script, arguments: ["seconds": seconds], contentWorld: world)
        return (result as? Bool) ?? false
    }

    /// Sets the main video's speed (and the rate the speed memory keeps applying on this page).
    @discardableResult
    public static func setRate(_ rate: Double, in webView: WKWebView) async -> Bool {
        guard let rate = PlaybackSpeed.clamped(rate) else { return false }
        let script = pick + """
        if (window.__wispSpeeds) window.__wispSpeeds.set(rate);
        const video = pickVideo(); if (!video) return false;
        if (window.__wispSpeeds) window.__wispSpeeds.ownChange = Date.now();
        video.playbackRate = rate; return true;
        """
        let result = try? await webView.callAsyncJavaScript(script, arguments: ["rate": rate], contentWorld: world)
        return (result as? Bool) ?? false
    }

    /// Plays or pauses the main video.
    public static func togglePlayback(in webView: WKWebView) async {
        let script = pick + "const video = pickVideo(); if (!video) return; if (video.paused) video.play(); else video.pause();"
        _ = try? await webView.callAsyncJavaScript(script, contentWorld: world)
    }

    // MARK: Transcript

    /// Where a transcript came from, for the panel's footnote.
    public enum TranscriptSource: Equatable, Sendable {
        case captions, youTube, youTubePanel
    }

    /// The video's transcript, when the site exposes one: the video's own caption track, YouTube's caption file,
    /// or YouTube's transcript panel (opened if needed). Nil when there's none.
    public static func transcript(in webView: WKWebView) async -> (lines: [TranscriptLine], source: TranscriptSource)? {
        if let cues = await captionCues(in: webView), !cues.isEmpty {
            let lines = Transcript.lines(fromCues: cues)
            if !lines.isEmpty { return (lines, .captions) }
        }
        guard let url = webView.url, LecturePage.isYouTube(url) else { return nil }
        if let lines = await youTubeCaptionFile(in: webView), !lines.isEmpty { return (lines, .youTube) }
        if let lines = await youTubePanel(in: webView), !lines.isEmpty { return (lines, .youTubePanel) }
        return nil
    }

    static let cuesScript = pick + """
    const video = pickVideo();
    if (!video || !video.textTracks) return null;
    const tracks = [...video.textTracks].filter(t => t.kind === 'captions' || t.kind === 'subtitles');
    const track = tracks.find(t => t.mode === 'showing') || tracks[0];
    if (!track) return null;
    const before = track.mode;
    if (before === 'disabled') track.mode = 'hidden';
    for (let i = 0; i < 30 && !(track.cues && track.cues.length); i++) await new Promise(r => setTimeout(r, 100));
    const cues = track.cues ? [...track.cues].map(cue => [cue.startTime, cue.text || '']) : [];
    if (before === 'disabled') track.mode = before;
    return cues;
    """

    static func captionCues(in webView: WKWebView) async -> [(start: Double, text: String)]? {
        guard let raw = try? await webView.callAsyncJavaScript(cuesScript, contentWorld: world) as? [[Any]] else { return nil }
        return raw.compactMap { pair in
            guard pair.count == 2, let start = (pair[0] as? NSNumber)?.doubleValue, let text = pair[1] as? String else { return nil }
            return (start, text)
        }
    }

    /// YouTube's caption files for this video, from its player, in the page's own world (read only). Only links to
    /// YouTube's own timed-text service are used.
    static let youTubeTracksScript = """
    const player = document.querySelector('#movie_player');
    const response = (player && typeof player.getPlayerResponse === 'function' && player.getPlayerResponse())
      || window.ytInitialPlayerResponse;
    const tracks = response && response.captions && response.captions.playerCaptionsTracklistRenderer
      && response.captions.playerCaptionsTracklistRenderer.captionTracks;
    return Array.isArray(tracks) ? tracks.map(t => ({ url: String(t.baseUrl || ''), lang: String(t.languageCode || ''),
                                                       auto: t.kind === 'asr' })) : [];
    """

    static let fetchScript = """
    try {
      const response = await fetch(url, { credentials: 'include' });
      return response.ok ? await response.text() : '';
    } catch (e) { return ''; }
    """

    static func youTubeCaptionFile(in webView: WKWebView) async -> [TranscriptLine]? {
        guard let tracks = try? await webView.callAsyncJavaScript(youTubeTracksScript, contentWorld: .page) as? [[String: Any]] else { return nil }
        let candidates = tracks.compactMap { track -> (url: URL, lang: String, auto: Bool)? in
            guard let text = track["url"] as? String, let url = URL(string: text), isYouTubeTimedText(url) else { return nil }
            return (url, track["lang"] as? String ?? "", track["auto"] as? Bool ?? false)
        }
        // Written captions in the Mac's language first, then any written ones, then automatic ones.
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let ordered = candidates.sorted { a, b in
            if a.auto != b.auto { return !a.auto }
            return a.lang.hasPrefix(language) && !b.lang.hasPrefix(language)
        }
        guard let best = ordered.first,
              var components = URLComponents(url: best.url, resolvingAgainstBaseURL: false) else { return nil }
        components.queryItems = (components.queryItems ?? []).filter { $0.name != "fmt" } + [URLQueryItem(name: "fmt", value: "json3")]
        guard let url = components.url,
              let text = try? await webView.callAsyncJavaScript(fetchScript, arguments: ["url": url.absoluteString],
                                                                contentWorld: world) as? String, !text.isEmpty else { return nil }
        let lines = Transcript.lines(fromYouTubeJSON: Data(text.utf8))
        return lines.isEmpty ? Transcript.lines(fromTimedTextXML: text) : lines
    }

    /// Only YouTube's own timed-text service, over HTTPS.
    static func isYouTubeTimedText(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return (host == "youtube.com" || host.hasSuffix(".youtube.com")) && url.path().hasPrefix("/api/timedtext")
    }

    /// Reads both YouTube's transcript panels: the current one (`transcript-segment-view-model`, 2026) and the
    /// older `ytd-transcript-segment-renderer`.
    static let panelScript = """
    const text = (row, selector) => ((row.querySelector(selector) || {}).textContent || '').trim();
    const rows = () => {
      const modern = [...document.querySelectorAll('transcript-segment-view-model')].map(row => [
        text(row, '.ytwTranscriptSegmentViewModelTimestamp'), text(row, 'span[role="text"], .ytAttributedStringHost')]);
      if (modern.length) return modern;
      return [...document.querySelectorAll('ytd-transcript-segment-renderer')].map(row => [
        text(row, '.segment-timestamp'), text(row, '.segment-text')]);
    };
    let found = rows();
    if (!found.length) {
      const button = document.querySelector('ytd-video-description-transcript-section-renderer button')
        || [...document.querySelectorAll('button')].find(b => /transcript/i.test(b.getAttribute('aria-label') || b.textContent || ''));
      if (!button) return [];
      button.click();
      for (let i = 0; i < 50 && !(found = rows()).length; i++) await new Promise(r => setTimeout(r, 100));
    }
    return found;
    """

    /// YouTube's "Show transcript" panel, opened if it isn't already.
    static func youTubePanel(in webView: WKWebView) async -> [TranscriptLine]? {
        guard let raw = try? await webView.callAsyncJavaScript(panelScript, contentWorld: world) as? [[String]] else { return nil }
        return Transcript.lines(fromLabeled: raw.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil })
    }
}
