import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Forgetting a site in a real WebKit store: its cookies and stored data go, other sites' stay.
@MainActor
@Suite("Forget a site in WebKit", .serialized)
struct ForgetSiteWebTests {
    private func cookie(_ name: String, _ domain: String) -> HTTPCookie {
        HTTPCookie(properties: [.name: name, .value: "1", .domain: domain, .path: "/", .secure: "TRUE",
                                .expires: Date.now.addingTimeInterval(3600)])!
    }

    @Test func onlyThatSiteIsForgotten() async throws {
        let store = WKWebsiteDataStore.nonPersistent()
        for (name, domain) in [("session", ".shop.example"), ("login", "accounts.shop.example"), ("pref", "news.example"),
                               ("other", "notshop.example")] {
            await store.httpCookieStore.setCookie(cookie(name, domain))
        }
        // Stored data from a real page on the site.
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.loadHTMLString("<script>localStorage.cart = 'socks'</script>", baseURL: URL(string: "https://shop.example/")!)
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(200))
        let before = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()).map(\.displayName)
        #expect(before.contains("shop.example"))

        await WebsiteDataCleaner.forget(sites: ["shop.example"], in: [store])

        let names = Set(await store.httpCookieStore.allCookies().map(\.name))
        #expect(names == ["pref", "other"])
        let after = await store.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()).map(\.displayName)
        #expect(!after.contains("shop.example"))
        #expect(after.contains("news.example"))
    }
}
