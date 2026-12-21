import AppKit
import BrowserCore
import Testing
import WebKit
@testable import PageMemory

/// The page-memory scripts (typed text, highlights) on real pages in a real off-screen web view.
@MainActor
@Suite("Page memory scripts")
struct PageMemoryScriptTests {
    final class Recorder {
        var messages: [PageMemoryMessage] = []
    }

    private func load(_ body: String, recorder: Recorder) async throws -> (WKWebView, NSWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let controller = WKUserContentController()
        controller.addUserScript(PageMemoryScripts.typedTextScript())
        controller.addUserScript(PageMemoryScripts.highlightsScript())
        controller.addScriptMessageHandler(PageMemoryScripts { _, _, message in recorder.messages.append(message) },
                                           contentWorld: PageMemoryScripts.world, name: PageMemoryScripts.handlerName)
        configuration.userContentController = controller
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 900, height: 700), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: configuration)
        window.contentView = webView
        window.orderFrontRegardless()
        webView.loadHTMLString("<html><body>\(body)</body></html>", baseURL: URL(string: "https://school.example/essay")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        return (webView, window)
    }

    private let article = """
    <article><p id="a">Plants make food from light. The cell is the unit of life.</p>
    <p id="b">Every cell has a membrane, and the cell divides to grow.</p></article>
    """

    @Test func highlightsTheSelectionAndFindsItAgain() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(article, recorder: recorder)
        defer { window.close() }
        // Select the second "the cell" (in paragraph b).
        _ = try await webView.evaluateJavaScript("""
            const text = document.getElementById('b').firstChild;
            const start = text.data.indexOf('the cell');
            const range = document.createRange();
            range.setStart(text, start); range.setEnd(text, start + 8);
            getSelection().removeAllRanges(); getSelection().addRange(range); true
            """)
        #expect(await PageMemoryScripts.highlightSelection(in: webView))
        try await Task.sleep(for: .milliseconds(150))
        let marked = try await webView.evaluateJavaScript(
            "[...document.querySelectorAll('mark.wisp-highlight')].map(m => m.parentElement.id + ':' + m.textContent).join()")
        #expect(marked as? String == "b:the cell")
        guard case .highlighted(let id, let quote)? = recorder.messages.last else {
            Issue.record("No highlight message")
            return
        }
        #expect(quote.exact == "the cell")

        // A fresh copy of the page: the saved quote lands on the same words, not the first "The cell".
        webView.loadHTMLString("<html><body>\(article)</body></html>", baseURL: URL(string: "https://school.example/essay")!)
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        let found = await PageMemoryScripts.show([Highlight(id: id, quote: quote, created: .now)], in: webView)
        #expect(found == 1)
        let again = try await webView.evaluateJavaScript(
            "[...document.querySelectorAll('mark.wisp-highlight')].map(m => m.parentElement.id).join()")
        #expect(again as? String == "b")
        await PageMemoryScripts.remove(id, in: webView)
        let left = try await webView.evaluateJavaScript("document.querySelectorAll('mark.wisp-highlight').length")
        #expect(left as? Int == 0)
        #expect(try await webView.evaluateJavaScript("document.getElementById('b').textContent") as? String
                == "Every cell has a membrane, and the cell divides to grow.")
    }

    @Test func putsTypedTextBackOnlyIntoEmptyFields() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load("""
            <form id="f" onsubmit="event.preventDefault()">
              <textarea id="essay"></textarea>
              <input id="title" type="text" value="Already here">
              <input id="pw" type="password">
            </form>
            <script>window.inputs = 0; document.addEventListener('input', () => window.inputs += 1);</script>
            """, recorder: recorder)
        defer { window.close() }
        let drafts = [
            TypedTextDraft(page: "p", field: "#essay", label: "", text: "My lost paragraph", saved: .now),
            TypedTextDraft(page: "p", field: "#title", label: "", text: "Not over what's there", saved: .now),
            TypedTextDraft(page: "p", field: "#pw", label: "", text: "never", saved: .now),
        ]
        #expect(await PageMemoryScripts.restore(drafts, in: webView) == 1)
        #expect(try await webView.evaluateJavaScript("document.getElementById('essay').value") as? String == "My lost paragraph")
        #expect(try await webView.evaluateJavaScript("document.getElementById('title').value") as? String == "Already here")
        #expect(try await webView.evaluateJavaScript("document.getElementById('pw').value") as? String == "")
        // The page hears it like typing (frameworks keep their state in step).
        #expect(try await webView.evaluateJavaScript("window.inputs") as? Int == 1)

        // Sending the form drops its drafts.
        _ = try await webView.evaluateJavaScript("document.getElementById('f').requestSubmit(); true")
        try await Task.sleep(for: .milliseconds(150))
        guard case .submitted(let fields)? = recorder.messages.last else {
            Issue.record("No submitted message")
            return
        }
        #expect(fields.contains("#essay"))
        #expect(!fields.contains("#pw"))
    }

    @Test func untrustedInputIsIgnored() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load("<textarea id='t'></textarea>", recorder: recorder)
        defer { window.close() }
        // A page faking input events can't make Wisp keep text.
        _ = try await webView.evaluateJavaScript("""
            const t = document.getElementById('t'); t.value = 'scripted text here';
            t.dispatchEvent(new Event('input', { bubbles: true })); true
            """)
        try await Task.sleep(for: .milliseconds(1100))
        #expect(recorder.messages.isEmpty)
    }
}
