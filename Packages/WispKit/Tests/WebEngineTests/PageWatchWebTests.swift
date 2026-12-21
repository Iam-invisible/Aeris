import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Page watch on a real page: the watched element's text is read, and a missing one reads as nil.
@MainActor
@Suite("Page watch on a page", .serialized)
struct PageWatchWebTests {
    @Test func readsTheWatchedElement() async throws {
        let webView = WKWebView()
        webView.loadHTMLString("<main><p class='price'>  $12.99 </p><p id='empty'> </p></main>",
                               baseURL: URL(string: "https://shop.example/"))
        var text: String?
        for _ in 0..<250 where text == nil {
            try await Task.sleep(for: .milliseconds(20))
            text = await PageWatchScript.read("main > p.price", in: webView)
        }
        #expect(text == "$12.99")
        let missing = await PageWatchScript.read(".missing", in: webView)
        #expect(missing == nil)
        let empty = await PageWatchScript.read("#empty", in: webView)
        #expect(empty == nil)
        let invalid = await PageWatchScript.read("p[", in: webView)
        #expect(invalid == nil)
    }
}
