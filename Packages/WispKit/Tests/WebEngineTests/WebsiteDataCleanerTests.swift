import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Clean up against real (in-memory) WebKit data stores: counting sites, clearing, and keeping favorites.
@MainActor
@Suite("Clean up in WebKit", .serialized)
struct WebsiteDataCleanerTests {
    func cookie(_ name: String, _ domain: String) -> HTTPCookie {
        HTTPCookie(properties: [.name: name, .value: "1", .domain: domain, .path: "/",
                                .expires: Date().addingTimeInterval(86_400)])!
    }

    func store(cookies: [HTTPCookie]) async -> WKWebsiteDataStore {
        let store = WKWebsiteDataStore.nonPersistent()
        for cookie in cookies { await store.httpCookieStore.setCookie(cookie) }
        return store
    }

    func cookieDomains(_ store: WKWebsiteDataStore) async -> Set<String> {
        Set(await store.httpCookieStore.allCookies().map(\.domain))
    }

    @Test func sortsDataTypesIntoItems() {
        let cache = WebsiteDataCleaner.dataTypes(for: .cache)
        let cookies = WebsiteDataCleaner.dataTypes(for: .cookies)
        let site = WebsiteDataCleaner.dataTypes(for: .siteData)
        #expect(cache.contains(WKWebsiteDataTypeDiskCache))
        #expect(cookies == [WKWebsiteDataTypeCookies])
        #expect(site.contains(WKWebsiteDataTypeLocalStorage))
        #expect(cache.isDisjoint(with: site) && cookies.isDisjoint(with: site))
        // Every type WebKit has is in one item (the cache list also names types older systems had).
        #expect(cache.union(cookies).union(site).isSuperset(of: WKWebsiteDataStore.allWebsiteDataTypes()))
        #expect(WebsiteDataCleaner.dataTypes(for: .history).isEmpty)
    }

    @Test func countsCookieSitesAcrossStores() async {
        let first = await store(cookies: [cookie("a", ".example.com"), cookie("b", "mail.example.com")])
        let second = await store(cookies: [cookie("c", ".other.test")])
        let amounts = await WebsiteDataCleaner.measure([first, second])
        #expect(amounts[.cookies]?.count == 2)
        #expect(amounts[.history] == nil)
    }

    @Test func measuresSiteDataSizes() async throws {
        let id = UUID()
        defer { Task { try? await WKWebsiteDataStore.remove(forIdentifier: id) } }
        let store = WKWebsiteDataStore(forIdentifier: id)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.loadSimulatedRequest(URLRequest(url: URL(string: "https://notes.test/")!), responseHTML: """
        <script>localStorage.setItem('draft', 'x'.repeat(200000)); document.title = 'saved'</script>
        """)
        for _ in 0..<100 where webView.title != "saved" { try await Task.sleep(for: .milliseconds(30)) }
        try await Task.sleep(for: .milliseconds(300))
        let amounts = await WebsiteDataCleaner.measure([store])
        #expect(amounts[.siteData]?.count == 1)
        if WKWebsiteDataStore.instancesRespond(to: NSSelectorFromString("_fetchDataRecordsOfTypes:withOptions:completionHandler:")) {
            // WebKit stores it compactly, so well under the 200,000 characters written, but clearly measured.
            #expect((amounts[.siteData]?.bytes ?? 0) > 10_000)
        }
        await WebsiteDataCleaner.clear([.siteData], since: nil, keeping: .none, in: [store])
        #expect(await WebsiteDataCleaner.measure([store])[.siteData]?.count == 0)
        _ = webView
    }

    @Test func clearsCookiesButKeepsFavoritesSites() async {
        let store = await store(cookies: [cookie("sid", ".example.com"), cookie("login", "accounts.example.com"),
                                          cookie("track", ".ads.test")])
        let keep = CleanupKeepList(urls: [URL(string: "https://mail.example.com/")!])
        await WebsiteDataCleaner.clear([.cookies], since: nil, keeping: keep, in: [store])
        #expect(await cookieDomains(store) == [".example.com", "accounts.example.com"])
    }

    @Test func shorterRangePutsKeptCookiesBack() async {
        let store = await store(cookies: [cookie("sid", ".example.com"), cookie("track", ".ads.test")])
        let keep = CleanupKeepList(sites: ["example.com"])
        await WebsiteDataCleaner.clear([.cookies], since: Date().addingTimeInterval(-3600), keeping: keep, in: [store])
        #expect(await cookieDomains(store) == [".example.com"])
    }

    @Test func clearsEverythingWithoutAKeepList() async {
        let store = await store(cookies: [cookie("sid", ".example.com"), cookie("track", ".ads.test")])
        await WebsiteDataCleaner.clear([.cookies, .siteData], since: nil, keeping: .none, in: [store])
        #expect(await cookieDomains(store).isEmpty)
    }

    @Test func cacheOnlyLeavesCookies() async {
        let store = await store(cookies: [cookie("sid", ".example.com")])
        await WebsiteDataCleaner.clear([.cache], since: nil, keeping: .none, in: [store])
        #expect(await cookieDomains(store) == [".example.com"])
    }
}
