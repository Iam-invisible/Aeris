import Testing
import WebKit
@testable import MiniPlayer

/// The web player script against a stand-in for Spotify's player bar (same `data-testid`s), in a real web view.
@MainActor
@Suite("Spotify web player bridge")
struct SpotifyWebBridgeTests {
    final class Collector: NSObject, WKScriptMessageHandler {
        var bodies: [[String: Any]] = []
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if let body = message.body as? [String: Any] { bodies.append(body) }
        }
    }

    static let smartShuffle = #"<button data-testid="control-button-shuffle" aria-label="Enable Smart Shuffle for Calm">s</button>"#
    static let repeatOff = #"<button data-testid="control-button-repeat" role="checkbox" aria-checked="false" aria-label="Enable repeat">r</button>"#

    static func page(shuffle: String = smartShuffle, repeat: String = repeatOff) -> String {
    """
    \(shuffle)
    <button data-testid="control-button-skip-back">b</button>
    <button data-testid="control-button-playpause" aria-label="Pause">p</button>
    <button data-testid="control-button-skip-forward">f</button>
    \(`repeat`)
    <div data-testid="playback-position">0:21</div>
    <div data-testid="playback-progressbar"><input type="range" min="0" max="286000" value="21000"></div>
    <div data-testid="playback-duration">4:46</div>
    <script>
      window.clicks = [];
      document.querySelectorAll("button").forEach(b => b.addEventListener("click", () => clicks.push(b.dataset.testid)));
      window.seeks = [];
      document.querySelector("input").addEventListener("change", e => seeks.push(Number(e.target.value)));
      navigator.mediaSession.metadata = new MediaMetadata({ title: "Song", artist: "Band", album: "Record",
        artwork: [{ src: "https://i.scdn.co/image/small", sizes: "64x64" }, { src: "https://i.scdn.co/image/big", sizes: "640x640" }] });
      navigator.mediaSession.playbackState = "playing";
    </script>
    """
    }

    func load(host: String = "open.spotify.com", page: String = page()) async throws -> (WKWebView, Collector) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let collector = Collector()
        configuration.userContentController.add(collector, contentWorld: SpotifyWebBridge.world, name: SpotifyWebBridge.handlerName)
        configuration.userContentController.addUserScript(SpotifyWebBridge.userScript())
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.loadHTMLString(page, baseURL: URL(string: "https://\(host)/"))
        for _ in 0..<150 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        for _ in 0..<50 where collector.bodies.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        return (webView, collector)
    }

    @Test func reportsTheSong() async throws {
        let (_, collector) = try await load()
        let body = try #require(collector.bodies.first)
        #expect(body["title"] as? String == "Song")
        #expect(body["artist"] as? String == "Band")
        #expect(body["artwork"] as? String == "https://i.scdn.co/image/big")
        #expect(body["playing"] as? Bool == true)
        #expect((body["position"] as? NSNumber)?.doubleValue == 21)
        #expect((body["duration"] as? NSNumber)?.doubleValue == 286)
        #expect(body["shuffle"] as? Bool == true)
        #expect(body["repeat"] as? Bool == false)
    }

    /// Spotify's labels say what the next press does, and may come from hidden text or another element.
    @Test func readsShuffleAndRepeatFromTheirLabels() async throws {
        let off = try await load(page: Self.page(
            shuffle: #"<button data-testid="control-button-shuffle"><span hidden>Enable Shuffle for Calm</span>s</button>"#,
            repeat: #"<button data-testid="control-button-repeat" aria-labelledby="r">r</button><i id="r">Enable repeat</i>"#)).1
        #expect(off.bodies.first?["shuffle"] as? Bool == false)
        #expect(off.bodies.first?["repeat"] as? Bool == false)
        let on = try await load(page: Self.page(
            shuffle: #"<button data-testid="control-button-shuffle" title="Disable Shuffle">s</button>"#,
            repeat: #"<button data-testid="control-button-repeat" aria-label="Enable repeat one">r</button>"#)).1
        #expect(on.bodies.first?["shuffle"] as? Bool == true)
        #expect(on.bodies.first?["repeat"] as? Bool == true)
    }

    /// Spotify renamed shuffle's test ID for Smart Shuffle: found by a similar ID, or as the button before skip back.
    @Test func findsShuffleWithoutItsOldTestID() async throws {
        let renamed = try await load(page: Self.page(
            shuffle: #"<button data-testid="control-button-smart-shuffle" aria-label="Disable Shuffle">s</button>"#)).1
        #expect(renamed.bodies.first?["shuffle"] as? Bool == true)
        let unnamed = try await load(page: Self.page(shuffle: #"<button aria-label="Enable Smart Shuffle for Calm">s</button>"#,
                                                     repeat: #"<button aria-label="Enable repeat">r</button>"#)).1
        #expect(unnamed.bodies.first?["shuffle"] as? Bool == true)
        #expect(unnamed.bodies.first?["repeat"] as? Bool == false)
    }

    @Test func pressesThePagesButtonsAndScrubs() async throws {
        let (webView, _) = try await load()
        await SpotifyWebBridge.perform(.next, in: webView)
        await SpotifyWebBridge.perform(.playPause, in: webView)
        await SpotifyWebBridge.perform(.`repeat`, in: webView)
        await SpotifyWebBridge.seek(toFraction: 0.5, in: webView)
        let clicks = try await webView.callAsyncJavaScript("return clicks", contentWorld: .page) as? [String]
        #expect(clicks == ["control-button-skip-forward", "control-button-playpause", "control-button-repeat"])
        let seeks = try await webView.callAsyncJavaScript("return seeks", contentWorld: .page) as? [NSNumber]
        #expect(seeks?.map(\.doubleValue) == [143_000])
    }

    @Test func staysOffOtherSites() async throws {
        let (webView, collector) = try await load(host: "example.com")
        #expect(collector.bodies.isEmpty)
        let present = try await webView.callAsyncJavaScript("return !!window.__wispSpotify", contentWorld: SpotifyWebBridge.world)
        #expect(present as? Bool == false)
    }
}
