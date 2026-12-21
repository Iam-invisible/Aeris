import BrowserCore
import Foundation
import WebKit

/// Lecture mode's speed memory: videos on a site start at the speed you last picked there, whether you picked it
/// in Wisp's lecture panel or in the site's own player (YouTube's settings menu, say).
///
/// A small script in Wisp's own content world, installed only while Lecture mode is on. It knows only its own
/// site's speed (the list is filtered into the script by host when it runs), applies it when a video loads or
/// plays, and reports a speed change made right after you clicked or pressed a key, so a site resetting the speed
/// on its own isn't mistaken for your choice.
public final class PlaybackSpeedMemory: NSObject, WKScriptMessageHandlerWithReply {
    public static let scriptName = "wisp.playbackSpeeds"
    public static let handlerName = "wispPlaybackSpeed"
    public static var world: WKContentWorld { LectureVideo.world }

    /// A speed picked on a site (host without "www.").
    private let picked: @MainActor (String, Double) -> Void

    public init(picked: @escaping @MainActor (String, Double) -> Void) {
        self.picked = picked
    }

    /// The script, with the remembered speeds. Reinstalled when they change (pages opened after that get it).
    public static func userScript(speeds: [String: Double]) -> WKUserScript {
        let json = (try? JSONSerialization.data(withJSONObject: speeds)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return WKUserScript(source: source.replacingOccurrences(of: "__SPEEDS__", with: json), injectionTime: .atDocumentEnd,
                            forMainFrameOnly: true, in: world)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        let host = message.frameInfo.securityOrigin.host
        guard message.frameInfo.isMainFrame, !host.isEmpty, let rate = (message.body as? NSNumber)?.doubleValue,
              let url = URL(string: "https://\(host)/"), let site = PlaybackSpeed.site(for: url) else { return }
        MainActor.assumeIsolated { picked(site, rate) }
    }

    static let source = #"""
    (() => {
      if (window.__wispSpeeds) return;
      const all = __SPEEDS__;
      const host = location.hostname.replace(/^www\./, "");
      const site = Object.keys(all).filter(s => host === s || host.endsWith("." + s)).sort((a, b) => b.length - a.length)[0];
      let wanted = site ? Number(all[site]) : null;
      let lastInput = 0;
      const memory = { ownChange: 0, set(rate) { wanted = rate; } };
      Object.defineProperty(window, "__wispSpeeds", { value: memory });
      const input = e => { if (e.isTrusted) lastInput = Date.now(); };
      addEventListener("pointerdown", input, true);
      addEventListener("keydown", input, true);
      const apply = video => {
        if (!wanted || Math.abs(video.playbackRate - wanted) < 0.001) return;
        memory.ownChange = Date.now();
        video.playbackRate = wanted;
      };
      const isVideo = target => target && target.tagName === "VIDEO";
      document.addEventListener("loadedmetadata", e => { if (isVideo(e.target)) apply(e.target); }, true);
      document.addEventListener("play", e => { if (isVideo(e.target)) apply(e.target); }, true);
      document.addEventListener("ratechange", e => {
        const video = e.target;
        if (!isVideo(video) || Date.now() - memory.ownChange < 400) return;
        if (Date.now() - lastInput < 4000) {
          wanted = video.playbackRate;
          try { window.webkit.messageHandlers.wispPlaybackSpeed.postMessage(video.playbackRate); } catch (error) {}
        } else {
          apply(video); // the site changed it by itself (a new video resetting to 1×)
        }
      }, true);
      for (const video of document.querySelectorAll("video")) if (video.readyState > 0) apply(video);
    })();
    """#
}
