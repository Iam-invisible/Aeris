import BrowserCore
import Testing
import WebKit
@testable import Assistant

/// The page text the assistant reads, from a real (off-screen) WKWebView. The model itself isn't called:
/// it may not be on the Mac running the tests.
@MainActor
@Suite("Assistant")
struct AssistantTests {
    private func load(_ html: String) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://news.example/story")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        return webView
    }

    @Test func readsTheArticleNotTheChrome() async throws {
        let paragraph = String(repeating: "The council voted to rebuild the bridge in stone. ", count: 20)
        let webView = try await load("""
            <html><head><title>Bridge vote</title></head><body>
            <nav>Home · World · Sport</nav>
            <article><h1>Bridge vote</h1><p>\(paragraph)</p></article>
            <footer>Contact us</footer></body></html>
            """)
        let page = try #require(await PageReader.read(webView))
        #expect(page.title == "Bridge vote")
        #expect(page.text.contains("rebuild the bridge in stone"))
        #expect(!page.text.contains("Contact us"))
        #expect(page.url?.host() == "news.example")
    }

    @Test func fallsBackToTheWholePageForShortArticles() async throws {
        let webView = try await load("<html><body><main>Short</main><p>Everything else on the page.</p></body></html>")
        let page = try #require(await PageReader.read(webView))
        #expect(page.text.contains("Everything else on the page."))
    }

    @Test func emptyPageHasNothingToRead() async throws {
        let webView = try await load("<html><body></body></html>")
        #expect(await PageReader.read(webView) == nil)
    }

    @Test func pageScriptsCantSeeTheReader() async throws {
        // The reader runs in its own content world; it leaves nothing on the page's window.
        let webView = try await load("<html><body><article>\(String(repeating: "Words here. ", count: 60))</article></body></html>")
        _ = await PageReader.read(webView)
        let leaked = try await webView.evaluateJavaScript("typeof main === 'undefined' && typeof text === 'undefined'") as? Bool
        #expect(leaked == true)
    }

    @Test func statusIsAnswered() {
        // Whatever this Mac supports, asking never crashes and an unavailable status explains itself.
        let status = AssistantAvailability.status
        #expect(status.isAvailable || status.message != nil)
    }
}
