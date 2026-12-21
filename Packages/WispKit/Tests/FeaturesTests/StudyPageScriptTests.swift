import AppKit
import BrowserCore
import Testing
import WebEngine
import WebKit
@testable import Study

/// Loads `html` in an off-screen web view, with optional user scripts, and waits for it.
@MainActor
private func studyPage(_ html: String, base: String = "https://study.test/", scripts: [WKUserScript] = []) async throws -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    scripts.forEach(configuration.userContentController.addUserScript)
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
    webView.loadHTMLString(html, baseURL: URL(string: base))
    for _ in 0..<150 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
    return webView
}

@MainActor
private func pageValue(_ webView: WKWebView, _ expression: String) async throws -> Any? {
    try await webView.callAsyncJavaScript("return \(expression);", contentWorld: .page)
}

/// Explain Simply's selection reader, on a real page.
@MainActor
@Suite("Selection reader")
struct SelectionReaderTests {
    @Test func readsTheSelectedTextAndWhereItIs() async throws {
        let webView = try await studyPage("<body style='margin:20px'><p id=p>Plants turn light into sugar.</p></body>")
        #expect(await SelectionReader.read(webView) == nil) // nothing selected yet

        _ = try await webView.callAsyncJavaScript("getSelection().selectAllChildren(document.getElementById('p'))",
                                                  contentWorld: .page)
        let selection = try #require(await SelectionReader.read(webView))
        #expect(selection.text == "Plants turn light into sugar.")
        #expect(selection.rect.minX >= 19 && selection.rect.minX <= 21)
        #expect(selection.rect.width > 50 && selection.rect.height > 5)
    }

    @Test func spaceOnlySelectionsDontCount() async throws {
        let webView = try await studyPage("<p id=p>   </p><p>words</p>")
        _ = try await webView.callAsyncJavaScript("getSelection().selectAllChildren(document.getElementById('p'))",
                                                  contentWorld: .page)
        #expect(await SelectionReader.read(webView) == nil)
    }
}

/// Lecture mode's video calls: state, seeking, speed and the transcript from the video's captions.
@MainActor
@Suite("Lecture video")
struct LectureVideoTests {
    @Test func noVideoMeansNoState() async throws {
        let webView = try await studyPage("<p>Just words</p>")
        #expect(await LectureVideo.state(in: webView) == nil)
        #expect(await LectureVideo.seek(to: 10, in: webView) == false)
        #expect(await LectureVideo.transcript(in: webView) == nil)
    }

    @Test func readsStateAndSetsTheSpeed() async throws {
        let webView = try await studyPage("<title>Cells 101</title><video width=320 height=180></video>")
        let state = try #require(await LectureVideo.state(in: webView))
        #expect(state.title == "Cells 101")
        #expect(state.isPaused)
        #expect(state.rate == 1)

        #expect(await LectureVideo.setRate(1.5, in: webView))
        #expect((try await pageValue(webView, "document.querySelector('video').playbackRate") as? NSNumber)?.doubleValue == 1.5)
        #expect(await LectureVideo.setRate(9, in: webView)) // too fast: held to the fastest speed
        #expect((try await pageValue(webView, "document.querySelector('video').playbackRate") as? NSNumber)?.doubleValue
                == PlaybackSpeed.range.upperBound)
        #expect(await LectureVideo.setRate(.nan, in: webView) == false)
        #expect(await LectureVideo.seek(to: 12, in: webView))
    }

    @Test func picksTheBiggestVideo() async throws {
        let webView = try await studyPage("<video id=a width=80 height=45></video><video id=b width=320 height=180></video>")
        #expect(await LectureVideo.setRate(1.25, in: webView))
        #expect((try await pageValue(webView, "document.getElementById('b').playbackRate") as? NSNumber)?.doubleValue == 1.25)
        #expect((try await pageValue(webView, "document.getElementById('a').playbackRate") as? NSNumber)?.doubleValue == 1)
    }

    @Test func transcriptFromTheVideosCaptions() async throws {
        let webView = try await studyPage("""
        <video width=320 height=180></video>
        <script>
          const track = document.querySelector('video').addTextTrack('captions', 'English', 'en');
          track.addCue(new VTTCue(0, 4, 'Welcome to the lecture.'));
          track.addCue(new VTTCue(4, 9, '<i>Today</i>: cells.'));
          track.mode = 'disabled';
        </script>
        """)
        let transcript = try #require(await LectureVideo.transcript(in: webView))
        #expect(transcript.source == .captions)
        #expect(transcript.lines.map(\.text) == ["Welcome to the lecture.", "Today: cells."])
        #expect(transcript.lines.map(\.start) == [0, 4])
        // The track is left as the page had it.
        #expect(try await pageValue(webView, "document.querySelector('video').textTracks[0].mode") as? String == "disabled")
    }

    @Test func transcriptFromYouTubesPanel() async throws {
        // A stand-in for YouTube's page: no caption list, and a "Show transcript" button that fills the panel.
        let webView = try await studyPage("""
        <video width=320 height=180></video>
        <button aria-label="Show transcript" onclick="fill()">Show transcript</button>
        <div id=panel></div>
        <script>
          function fill() {
            setTimeout(() => {
              for (const [time, text] of [['0:00', 'Hello and welcome'], ['1:05', 'Mitosis has four phases']]) {
                const row = document.createElement('ytd-transcript-segment-renderer');
                row.innerHTML = `<div class="segment-timestamp">${time}</div><div class="segment-text">${text}</div>`;
                document.getElementById('panel').append(row);
              }
            }, 150);
          }
        </script>
        """, base: "https://www.youtube.com/watch?v=abc123")
        let transcript = try #require(await LectureVideo.transcript(in: webView))
        #expect(transcript.source == .youTubePanel)
        #expect(transcript.lines.map(\.start) == [0, 65])
        #expect(transcript.lines.last?.text == "Mitosis has four phases")
    }

    @Test func transcriptFromYouTubesCurrentPanel() async throws {
        // YouTube's 2026 panel: transcript-segment-view-model rows, with chapter headings between them.
        let webView = try await studyPage("""
        <video width=320 height=180></video>
        <div class="ytd-video-description-transcript-section-renderer">
          <ytd-video-description-transcript-section-renderer><button onclick="fill()">Show transcript</button></ytd-video-description-transcript-section-renderer>
        </div>
        <div id=panel></div>
        <script>
          function fill() {
            document.getElementById('panel').innerHTML = `
              <h3>Chapter 1: Introduction example</h3>
              <transcript-segment-view-model><div class="ytwTranscriptSegmentViewModelTimestamp">0:04</div>
                <div class="ytwTranscriptSegmentViewModelTimestampA11yLabel">4 seconds</div>
                <span class="ytAttributedStringHost" role="text">This is a 3.</span></transcript-segment-view-model>
              <transcript-segment-view-model><div class="ytwTranscriptSegmentViewModelTimestamp">18:25</div>
                <div class="ytwTranscriptSegmentViewModelTimestampA11yLabel">18 minutes, 25 seconds</div>
                <span class="ytAttributedStringHost" role="text">Thanks for watching.</span></transcript-segment-view-model>`;
          }
        </script>
        """, base: "https://www.youtube.com/watch?v=abc123")
        let transcript = try #require(await LectureVideo.transcript(in: webView))
        #expect(transcript.source == .youTubePanel)
        #expect(transcript.lines.map(\.start) == [4, 1105])
        #expect(transcript.lines.map(\.text) == ["This is a 3.", "Thanks for watching."])
    }

    @Test func knowsWhenYouTubeIsPlayingAnAd() async throws {
        let webView = try await studyPage("""
        <div id="movie_player" class="html5-video-player ad-showing"><video width=320 height=180></video></div>
        """, base: "https://www.youtube.com/watch?v=abc123")
        #expect(await LectureVideo.state(in: webView)?.isAd == true)
        _ = try await webView.callAsyncJavaScript("document.getElementById('movie_player').classList.remove('ad-showing')",
                                                  contentWorld: .page)
        #expect(await LectureVideo.state(in: webView)?.isAd == false)
    }

    @Test func onlyYouTubesOwnCaptionFilesAreFetched() {
        #expect(LectureVideo.isYouTubeTimedText(URL(string: "https://www.youtube.com/api/timedtext?v=abc&lang=en")!))
        #expect(!LectureVideo.isYouTubeTimedText(URL(string: "http://www.youtube.com/api/timedtext?v=abc")!))
        #expect(!LectureVideo.isYouTubeTimedText(URL(string: "https://youtube.com.evil.test/api/timedtext")!))
        #expect(!LectureVideo.isYouTubeTimedText(URL(string: "https://www.youtube.com/watch?v=abc")!))
    }
}

/// The per-site speed memory script.
@MainActor
@Suite("Playback speed memory")
struct PlaybackSpeedMemoryTests {
    func rate(_ webView: WKWebView) async throws -> Double {
        (try await pageValue(webView, "document.querySelector('video').playbackRate") as? NSNumber)?.doubleValue ?? -1
    }

    @Test func appliesTheSitesSpeedWhenAVideoPlays() async throws {
        let script = PlaybackSpeedMemory.userScript(speeds: ["study.test": 1.5, "other.test": 2])
        let webView = try await studyPage("<video width=320 height=180></video>", base: "https://www.study.test/", scripts: [script])
        _ = try await webView.callAsyncJavaScript("document.querySelector('video').dispatchEvent(new Event('play'))", contentWorld: .page)
        #expect(try await rate(webView) == 1.5)

        // The site resets the speed by itself (no click or key just before): the remembered speed comes back.
        _ = try await webView.callAsyncJavaScript("""
        const video = document.querySelector('video');
        await new Promise(r => setTimeout(r, 500));
        video.playbackRate = 1;
        await new Promise(r => setTimeout(r, 200));
        """, contentWorld: .page)
        #expect(try await rate(webView) == 1.5)
    }

    @Test func leavesOtherSitesAlone() async throws {
        let script = PlaybackSpeedMemory.userScript(speeds: ["other.test": 2])
        let webView = try await studyPage("<video width=320 height=180></video>", scripts: [script])
        _ = try await webView.callAsyncJavaScript("document.querySelector('video').dispatchEvent(new Event('play'))", contentWorld: .page)
        #expect(try await rate(webView) == 1)
    }

    @Test func thePanelsSpeedIsKeptForThePage() async throws {
        let webView = try await studyPage("<video width=320 height=180></video>", scripts: [PlaybackSpeedMemory.userScript(speeds: [:])])
        #expect(await LectureVideo.setRate(1.75, in: webView))
        _ = try await webView.callAsyncJavaScript("document.querySelector('video').dispatchEvent(new Event('play'))", contentWorld: .page)
        #expect(try await rate(webView) == 1.75)
    }
}

/// Reading WebKit's right-click menu for Explain Simply.
@MainActor
@Suite("Web context menu")
struct WebContextMenuTests {
    func menu(_ identifiers: [String]) -> NSMenu {
        let menu = NSMenu()
        for id in identifiers {
            let item = NSMenuItem(title: id, action: nil, keyEquivalent: "")
            item.identifier = NSUserInterfaceItemIdentifier(id)
            menu.addItem(item)
        }
        return menu
    }

    @Test func knowsAMenuForSelectedText() {
        let selection = menu(["WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierCopy"])
        #expect(WebContextMenu.isForSelectedText(selection))
        #expect(WebContextMenu.selectionInsertionIndex(in: selection) == 2)
        let page = menu(["WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierReload"])
        #expect(!WebContextMenu.isForSelectedText(page))
        #expect(WebContextMenu.selectionInsertionIndex(in: page) == 0)
    }
}
