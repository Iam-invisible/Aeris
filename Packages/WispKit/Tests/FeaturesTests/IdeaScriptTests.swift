import AppKit
import BrowserCore
import Testing
import WebKit
@testable import PageMemory

/// Finding and marking known ideas on real pages in a real off-screen web view.
@MainActor
@Suite("Idea scripts")
struct IdeaScriptTests {
    final class Recorder { var messages: [IdeaMessage] = [] }

    private func load(_ body: String, recorder: Recorder = Recorder()) async throws -> (WKWebView, NSWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addScriptMessageHandler(
            IdeaScripts { _, message in recorder.messages.append(message) }, contentWorld: IdeaScripts.world, name: IdeaScripts.handlerName)
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 900, height: 700), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: configuration)
        window.contentView = webView
        window.orderFrontRegardless()
        webView.loadHTMLString("<html><body>\(body)</body></html>", baseURL: URL(string: "https://school.example/plants")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        return (webView, window)
    }

    private func inspect(_ webView: WKWebView) async throws -> (lines: Int, marked: [String]) {
        let value = try await webView.callAsyncJavaScript("return window.__wispIdeas.inspect()", contentWorld: IdeaScripts.world)
        let result = try #require(value as? [String: Any])
        return (result["lines"] as? Int ?? 0, result["marked"] as? [String] ?? [])
    }

    private let filler = String(repeating: "Leaves turn toward the sun and grow through spring and summer every year. ", count: 8)
    private var article: String {
        """
        <nav><a href="#">Osmosis</a></nav>
        <article><h1>Photosynthesis</h1>
        <p><b>Photosynthesis</b> happens in a <a href="#">chloroplast</a>. The <i>cell</i> membranes let water in by osmosis.
        Osmosis needs no energy.</p>
        <p>\(filler)</p>
        <p>Inside each chloroplast the <a href="#">Calvin cycle</a> makes sugar. The Calvin cycle runs without light.
        A cell. Membrane proteins help.</p></article>
        """
    }

    @Test func marksTheFirstMentionAndListsWhatIsNew() async throws {
        let (webView, window) = try await load(article)
        defer { window.close() }
        let page = try #require(await IdeaScripts.scan(webView, for: ["osmosis", "cell membrane", "photosynthesis", "entropy"]))
        #expect(Set(page.known) == ["osmosis", "cell membrane", "photosynthesis"])
        #expect(page.fresh.map(\.text) == ["chloroplast", "Calvin cycle"])
        let marks = try await inspect(webView)
        // Not the nav's link, not the heading, and across the <i>.
        #expect(Set(marks.marked) == ["osmosis", "cell membranes", "Photosynthesis"])
        #expect(marks.lines == 4) // "cell membranes" is two pieces: the <i> and the text after it
        #expect(await IdeaScripts.show("calvin cycle", in: webView))
        #expect(await !IdeaScripts.show("entropy", in: webView))
        await IdeaScripts.clear(webView)
        #expect(try await webView.evaluateJavaScript("document.querySelectorAll('wisp-layer').length") as? Int == 0)
    }

    /// A page must not be able to learn what you know, even by listing words and looking for marks.
    @Test func thePageCannotTellWhatMatched() async throws {
        let (webView, window) = try await load(article)
        defer { window.close() }
        let probe = """
        (() => { const l = document.querySelector('wisp-layer');
          return JSON.stringify([document.body.innerHTML.length, document.querySelectorAll('*').length, !!l, l && l.shadowRoot === null,
            l && l.outerHTML, typeof window.__wispIdeas, document.documentElement.scrollHeight, document.documentElement.scrollWidth]) })()
        """
        _ = await IdeaScripts.scan(webView, for: ["osmosis", "photosynthesis"])
        let matched = try await webView.evaluateJavaScript(probe) as? String
        _ = await IdeaScripts.scan(webView, for: ["entropy"])
        let unmatched = try await webView.evaluateJavaScript(probe) as? String
        #expect(matched != nil && matched == unmatched)
        #expect(matched?.contains("true,true") == true && matched?.contains("\"undefined\"") == true)
    }

    @Test func foldsWordsTheSameWayAsSwift() async throws {
        let (webView, window) = try await load(article)
        defer { window.close() }
        _ = await IdeaScripts.scan(webView, for: [])
        for text in ["The Cell Membranes", "Théories", "osmosis", "virus", "glass", "Krebs' cycle", "DNA", "a priori", "Newton’s laws",
                     "ATP (energy)", "gas", "the"] {
            let key = try await webView.callAsyncJavaScript("return window.__wispIdeas.keyOf(text)", arguments: ["text": text],
                                                            contentWorld: IdeaScripts.world) as? String
            #expect(key == IdeaTerm.key(text), "\(text)")
        }
    }

    @Test func shortPagesAreLeftAlone() async throws {
        let (webView, window) = try await load("<p>Osmosis is neat.</p>")
        defer { window.close() }
        #expect(await IdeaScripts.scan(webView, for: ["osmosis"]) == nil)
    }

    @Test func readsHoverMessages() {
        let body: [String: Any] = ["kind": "hovered", "key": "osmosis", "x": 10, "y": 20, "width": 30, "height": 8, "viewport": 450]
        #expect(IdeaScripts.parse(body, width: 900) == .hovered(key: "osmosis", rect: CGRect(x: 20, y: 40, width: 60, height: 16)))
        #expect(IdeaScripts.parse(["kind": "left"], width: 900) == .left)
        #expect(IdeaScripts.parse(["kind": "hovered"], width: 900) == nil)
    }

    @Test func aLongArticleIsQuick() async throws {
        let long = (0..<400).map { "<p>\(filler) concept\($0) <a href='#'>link number \($0)</a></p>" }.joined()
        let (webView, window) = try await load("<article>\(long)</article>")
        defer { window.close() }
        let keys = (0..<2_000).map { "concept\($0 * 3)" }
        let start = ContinuousClock.now
        let page = try #require(await IdeaScripts.scan(webView, for: keys))
        let took = ContinuousClock.now - start
        print("idea scan of ~40,000 words:", took)
        #expect(page.known.count == 134)
        #expect(took < .seconds(2))
    }
}
