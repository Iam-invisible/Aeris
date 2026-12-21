import Testing
import WebKit
@testable import WebEngine

/// The page process the Activity Monitor uses, read through a guarded private WebKit property.
@MainActor
@Suite("Web process identifier")
struct WebProcessIdentifierTests {
    @Test func loadedPageReportsItsProcess() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.loadHTMLString("<p>Hello</p>", baseURL: URL(string: "https://example.com/")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        // If a future WebKit drops the property, the Activity Monitor shows totals instead; this test then
        // says so rather than failing for the wrong reason.
        guard WKWebView.canReportWebProcessID else {
            Issue.record("WebKit no longer offers _webProcessIdentifier; the Activity Monitor falls back to totals")
            return
        }
        let pid = try #require(webView.wispWebProcessID)
        #expect(pid > 0 && pid != getpid())
    }
}
