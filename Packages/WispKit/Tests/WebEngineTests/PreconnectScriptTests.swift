import Testing
import WebKit
@testable import WebEngine

/// Runs the real preconnect script in a real (off-screen) WKWebView.
@MainActor
@Suite("Preconnect script")
struct PreconnectScriptTests {
    func makeWebView() async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(PreconnectScript.make())
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let html = """
        <html><head></head><body>
          <a id="other" href="https://other.example/page">other</a>
          <a id="same" href="/local">same</a>
          <a id="mail" href="mailto:x@example.com">mail</a>
        </body></html>
        """
        webView.loadHTMLString(html, baseURL: URL(string: "https://site.example/")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        return webView
    }

    func hover(_ id: String, in webView: WKWebView) async throws {
        _ = try await webView.evaluateJavaScript(
            "document.getElementById('\(id)').dispatchEvent(new MouseEvent('mouseover', {bubbles: true})); 0")
        try await Task.sleep(for: .milliseconds(200))
    }

    func preconnects(_ webView: WKWebView) async throws -> String {
        try await webView.evaluateJavaScript(
            "Array.from(document.querySelectorAll('link[rel=preconnect]')).map(l => l.href).join(',')") as? String ?? ""
    }

    @Test func hoveringAnotherSiteAddsOnePreconnect() async throws {
        let webView = try await makeWebView()
        try await hover("other", in: webView)
        try await hover("other", in: webView)
        #expect(try await preconnects(webView) == "https://other.example/")
    }

    @Test func sameSiteAndNonWebLinksAreIgnored() async throws {
        let webView = try await makeWebView()
        try await hover("same", in: webView)
        try await hover("mail", in: webView)
        #expect(try await preconnects(webView) == "")
    }
}
