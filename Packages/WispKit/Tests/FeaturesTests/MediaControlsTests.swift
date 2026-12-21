import Testing
import WebKit
@testable import MediaControls

/// The WebKit hooks media controls rely on.
@MainActor
@Suite("Media controls")
struct MediaControlsTests {
    @Test func webKitStillHasTheAudioHooks() {
        // If this fails after a macOS update, the speaker button and Mute Tab hide themselves (see TabAudio).
        #expect(TabAudio.isSupported)
    }

    @Test func observingAndMutingASilentPageIsSafe() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        var reports: [Bool] = []
        let observer = TabAudio.observe(webView) { reports.append($0) }
        webView.loadHTMLString("<p>quiet</p>", baseURL: URL(string: "https://quiet.test/"))
        for _ in 0..<100 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        TabAudio.setMuted(true, in: webView)
        TabAudio.setMuted(false, in: webView)
        #expect(reports.first == false) // the initial report
        #expect(!reports.contains(true))
        observer?.invalidate()
    }

    @Test func pictureInPictureNeedsAVideo() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.loadHTMLString("<p>No video here</p>", baseURL: URL(string: "https://novideo.test/"))
        for _ in 0..<100 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(await PictureInPicture.toggle(in: webView) == .noVideo)
    }
}

/// Wisp's video window's page script, in a real off-screen web view.
@MainActor
@Suite("Video window script")
struct VideoWindowScriptTests {
    /// A player (video plus its controls) inside a transformed column, the way many sites nest theirs.
    static let page = """
    <style>body { margin: 0 } #column { transform: translateX(0); width: 700px; margin: 40px }
    #player { position: relative; width: 640px; height: 360px } video { display: block; width: 640px; height: 360px; background: #333 }
    #controls { position: absolute; left: 0; right: 0; bottom: 0; height: 40px }</style>
    <div id="column"><p>Above the video</p><div id="wrap"><div id="player"><video></video><div id="controls"></div></div></div>
    <p>Comments</p></div>
    """

    func page(_ html: String, size: CGSize = CGSize(width: 400, height: 225)) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(origin: .zero, size: size), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://video.test/"))
        for _ in 0..<150 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        return webView
    }

    func rect(_ webView: WKWebView, _ selector: String) async throws -> CGRect {
        let value = try await webView.callAsyncJavaScript("""
            const r = document.querySelector(selector).getBoundingClientRect();
            return [r.x, r.y, r.width, r.height];
            """, arguments: ["selector": selector], contentWorld: .page)
        let numbers = (value as? [NSNumber])?.map(\.doubleValue) ?? []
        guard numbers.count == 4 else { return .null }
        return CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
    }

    @Test func pinsThePlayerOverThePageAndPutsItBack() async throws {
        let webView = try await page(Self.page)
        let before = try await rect(webView, "#player")
        let video = await VideoWindowScript.enter(in: webView)
        #expect(video != nil)
        // The player (with its controls), not the bare video, fills the page, despite the transformed column.
        #expect(try await rect(webView, "#player") == CGRect(x: 0, y: 0, width: 400, height: 225))
        #expect(try await rect(webView, "video") == CGRect(x: 0, y: 0, width: 400, height: 225))
        let controls = try await rect(webView, "#controls")
        #expect(controls.maxY == 225 && controls.width == 400)

        await VideoWindowScript.exit(in: webView)
        let after = try await rect(webView, "#player")
        #expect(after.size == before.size)
        let leftovers = try await webView.callAsyncJavaScript(
            "return document.querySelectorAll('[data-wisp-video-host], [data-wisp-video-chain], [data-wisp-video-inner], [data-wisp-video]').length",
            contentWorld: .page)
        #expect((leftovers as? Int) == 0)
    }

    @Test func aPlayerWithBlackBarsIsTheHostButAPlainColumnIsNot() async throws {
        // A 4:3 video in a positioned 16:9 player, inside a wider plain wrapper.
        let webView = try await page("""
            <style>body { margin: 0 } #wrap { width: 720px } #player { position: relative; width: 640px; height: 360px }
            video { display: block; width: 480px; height: 360px; margin: 0 auto }</style>
            <div id="wrap"><div id="player"><video></video></div></div>
            """)
        #expect(await VideoWindowScript.enter(in: webView) != nil)
        #expect(try await rect(webView, "#player") == CGRect(x: 0, y: 0, width: 400, height: 225))
        #expect(try await rect(webView, "#wrap").width == 720)
    }

    /// YouTube's pattern: the player sits in a same-size layout slot that the site hides when the page gets narrow,
    /// moving the player elsewhere; the video's own wrapper has no height. The player itself must float, not the slot.
    @Test func followsAPlayerTheSiteMovesOnResize() async throws {
        let webView = try await page("""
            <style>body { margin: 0 } #slot { width: 640px } #slot.gone { display: none } #bleed { position: relative }
            #player { position: relative; width: 640px; height: 360px }
            video { position: absolute; top: 0; left: 0; display: block; width: 640px; height: 360px }
            #controls { position: absolute; left: 0; right: 0; bottom: 0; height: 40px }</style>
            <p style="height: 300px">Title and comments</p><div id="bleed"></div>
            <div id="slot"><div id="outer"><div id="player"><div id="wrap"><video></video></div><div id="controls"></div></div></div></div>
            <script>addEventListener("resize", () => { if (innerWidth < 600) {
              document.getElementById("bleed").append(document.getElementById("outer"));
              document.getElementById("slot").className = "gone"; } });</script>
            """, size: CGSize(width: 800, height: 450))
        #expect(await VideoWindowScript.enter(in: webView) != nil)
        webView.frame = CGRect(x: 0, y: 0, width: 400, height: 225)
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(20))
            if try await rect(webView, "#slot").width == 0 { break }
        }
        #expect(try await rect(webView, "#slot").width == 0) // the site did move it
        #expect(try await rect(webView, "#player") == CGRect(x: 0, y: 0, width: 400, height: 225))
        #expect(try await rect(webView, "video") == CGRect(x: 0, y: 0, width: 400, height: 225))
        #expect(try await rect(webView, "#controls").maxY == 225)
    }

    @Test func playingOnlySkipsAPausedVideo() async throws {
        let webView = try await page(Self.page)
        #expect(await VideoWindowScript.enter(in: webView, playingOnly: true) == nil)
    }

    @Test func noVideoNoWindow() async throws {
        let webView = try await page("<p>Just text</p>")
        #expect(await VideoWindowScript.enter(in: webView) == nil)
    }
}

/// The per-tab volume script, in a real off-screen web view.
@MainActor
@Suite("Tab volume")
struct TabVolumeTests {
    func page(_ html: String) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(TabVolume.userScript())
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://volume.test/"))
        for _ in 0..<150 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        return webView
    }

    /// The element's real volume, read from Wisp's own world, where the page's wrapper doesn't apply.
    func realVolume(_ webView: WKWebView, _ expression: String = "document.querySelector('audio')") async throws -> Double {
        let value = try await webView.callAsyncJavaScript("return \(expression).volume;", contentWorld: .defaultClient)
        return (value as? NSNumber)?.doubleValue ?? -1
    }

    func pageVolume(_ webView: WKWebView) async throws -> Double {
        let value = try await webView.callAsyncJavaScript("return document.querySelector('audio').volume;", contentWorld: .page)
        return (value as? NSNumber)?.doubleValue ?? -1
    }

    @Test func scalesWhatThePagePlaysAndKeepsThePagesOwnValue() async throws {
        let webView = try await page("<audio></audio><script>document.querySelector('audio').volume = 0.8</script>")
        await TabVolume.apply(0.5, in: webView)
        #expect(abs(try await realVolume(webView) - 0.4) < 0.001)
        #expect(abs(try await pageVolume(webView) - 0.8) < 0.001)

        // The page changes its own volume afterwards: still scaled.
        _ = try await webView.callAsyncJavaScript("document.querySelector('audio').volume = 0.6", contentWorld: .page)
        #expect(abs(try await realVolume(webView) - 0.3) < 0.001)

        await TabVolume.apply(1, in: webView)
        #expect(abs(try await realVolume(webView) - 0.6) < 0.001)
    }

    @Test func untouchedUntilTurnedDown() async throws {
        let webView = try await page("<audio></audio>")
        await TabVolume.apply(1, in: webView)
        let wrapped = try await webView.callAsyncJavaScript(
            "return Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'volume').get.toString().includes('native code');",
            contentWorld: .page)
        #expect(wrapped as? Bool == true)
    }

    @Test func outOfRangeStillThrowsLikeThePage() async throws {
        let webView = try await page("<audio></audio>")
        await TabVolume.apply(0.5, in: webView)
        let threw = try await webView.callAsyncJavaScript(
            "try { document.querySelector('audio').volume = 2; return false } catch (e) { return true }", contentWorld: .page)
        #expect(threw as? Bool == true)
    }

    @Test func webAudioStillConnectsAndDisconnects() async throws {
        let webView = try await page("<p>tone</p>")
        await TabVolume.apply(0.3, in: webView)
        let result = try await webView.callAsyncJavaScript("""
            const context = new AudioContext();
            const tone = context.createOscillator();
            const returned = tone.connect(context.destination);
            tone.disconnect(context.destination);
            return returned === context.destination;
            """, contentWorld: .page)
        #expect(result as? Bool == true)
    }

    @Test func framesFollowTheMainFrame() async throws {
        let webView = try await page("<iframe srcdoc=\"<audio></audio>\"></iframe>")
        for _ in 0..<50 {
            let ready = try await webView.callAsyncJavaScript(
                "return !!document.querySelector('iframe').contentDocument?.querySelector('audio')", contentWorld: .defaultClient)
            if ready as? Bool == true { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        await TabVolume.apply(0.25, in: webView)
        let frameAudio = "document.querySelector('iframe').contentDocument.querySelector('audio')"
        var volume = -1.0
        for _ in 0..<50 {
            volume = try await realVolume(webView, frameAudio)
            if abs(volume - 0.25) < 0.001 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(abs(volume - 0.25) < 0.001)
    }
}
