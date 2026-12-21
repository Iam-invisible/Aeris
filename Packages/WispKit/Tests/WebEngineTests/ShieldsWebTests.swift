import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Shields in a real web view: requests are blocked and counted, ads are hidden, and turning Shields off for
/// a site takes effect on its next load without touching other tabs.
@MainActor
@Suite("Shields in WebKit", .serialized)
struct ShieldsWebTests {
    static let page = """
    <!doctype html><title>Shop</title>
    <div class="ad-banner">Buy now</div><div class="content">Hello</div><div data-ad="1">Sponsored</div>
    <img src="https://ads.example/banner.png"><img src="https://ads.example/pixel.gif">
    """

    func install(in profile: WebProfile) async throws {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: "##.ad-banner\n##[data-ad]\n||ads.example^\n")
        let build = builder.build()
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-shields-web-\(UUID().uuidString)")
        // Compiled lists are memory-mapped, so the files can go as soon as they're loaded.
        defer { try? FileManager.default.removeItem(at: storeURL) }
        let store = try #require(WKContentRuleListStore(url: storeURL))
        var lists: [WKContentRuleList] = []
        for document in build.documents {
            if let list = try await store.compileContentRuleList(forIdentifier: document.name,
                                                                 encodedContentRuleList: document.json) {
                lists.append(list)
            }
        }
        profile.setShieldsRules(lists, genericHiding: build.genericHiding, version: 1)
        profile.setUserScript(ShieldsCosmeticScript.make(), named: ShieldsCosmeticScript.name, requiresShields: true)
    }

    func load(_ controller: TabWebController, url: String = "https://shop.test/") async throws -> WKWebView {
        let webView = controller.ensureWebView()
        webView.loadSimulatedRequest(URLRequest(url: URL(string: url)!), responseHTML: Self.page)
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(300))
        return webView
    }

    /// Display of the generic-hidden banner (served by the cosmetic script) and the `[data-ad]` box (WebKit's list).
    func bannerDisplay(_ webView: WKWebView) async throws -> String? {
        let script = "getComputedStyle(document.querySelector('.ad-banner')).display + '/' + getComputedStyle(document.querySelector('[data-ad]')).display"
        let value = try await webView.evaluateJavaScript(script) as? String
        let parts = value?.split(separator: "/").map(String.init) ?? []
        return parts.count == 2 && parts[0] == parts[1] ? parts[0] : value
    }

    @Test func blocksHidesAndCanBeTurnedOffPerSite() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        try await install(in: profile)
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        var reported: [String] = []
        profile.onBlockedRequest = { reported.append($0.lastPathComponent) }

        let webView = try await load(controller)
        #expect(controller.tab.blockedCount == 2)
        #expect(reported.sorted() == ["banner.png", "pixel.gif"])
        // Who's tracking this page: the blocked requests, by site.
        #expect(controller.tab.trackers.sites == ["ads.example": 2])
        #expect(try await bannerDisplay(webView) == "none")

        profile.shieldsOffSites = ["shop.test"]
        _ = try await load(controller)
        #expect(controller.tab.blockedCount == 0)
        #expect(controller.tab.trackers.isEmpty) // a new page starts empty
        #expect(try await bannerDisplay(webView) == "block")

        // Other tabs keep their Shields.
        let other = TabWebController(tab: BrowserTab(), profile: profile)
        profile.shieldsOffSites = []
        let otherView = try await load(other)
        #expect(other.tab.blockedCount == 2)
        #expect(try await bannerDisplay(otherView) == "none")
    }

    /// Site hiding is anchored to the page's address (not `.*` + if-domain): it must still hide on the site and its
    /// subdomains, nowhere else, and an `$elemhide` exception still switches it off.
    @Test func siteHidingAppliesOnlyOnItsSite() async throws {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: "shop.test,news.test##.promo\n@@||news.test^$elemhide\n")
        let build = builder.build()
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-site-hiding-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: storeURL) }
        let store = try #require(WKContentRuleListStore(url: storeURL))
        var lists: [WKContentRuleList] = []
        for document in build.documents {
            lists.append(try #require(try await store.compileContentRuleList(forIdentifier: document.name,
                                                                            encodedContentRuleList: document.json)))
        }
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        profile.setShieldsRules(lists, genericHiding: build.genericHiding, version: 1)
        let controller = TabWebController(tab: BrowserTab(), profile: profile)

        func promoDisplay(on url: String) async throws -> String? {
            let webView = controller.ensureWebView()
            webView.loadSimulatedRequest(URLRequest(url: URL(string: url)!),
                                         responseHTML: "<!doctype html><div class=promo>Sale</div><div class=x>Hi</div>")
            try await Task.sleep(for: .milliseconds(100))
            for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
            try await Task.sleep(for: .milliseconds(200))
            return try await webView.evaluateJavaScript("getComputedStyle(document.querySelector('.promo')).display") as? String
        }
        #expect(try await promoDisplay(on: "https://shop.test/") == "none")
        #expect(try await promoDisplay(on: "https://www.shop.test/item") == "none")
        #expect(try await promoDisplay(on: "https://other.test/") == "block")
        #expect(try await promoDisplay(on: "https://notshop.test/") == "block")
        #expect(try await promoDisplay(on: "https://news.test/") == "block")
    }

    @Test func trackingParametersAreRemovedBeforeLoading() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        // The cleaned reload is a real request to an unreachable host, so it ends on our error page,
        // which still shows the address that was opened.
        _ = try await load(controller, url: "https://shop.test/item?id=7&utm_source=mail&fbclid=x")
        for _ in 0..<100 where controller.tab.url?.query != "id=7" { try await Task.sleep(for: .milliseconds(50)) }
        #expect(controller.tab.url?.absoluteString == "https://shop.test/item?id=7")

        profile.cleansLinks = false
        _ = try await load(controller, url: "https://shop.test/item?utm_source=mail")
        #expect(controller.tab.url?.query == "utm_source=mail")
    }
}
