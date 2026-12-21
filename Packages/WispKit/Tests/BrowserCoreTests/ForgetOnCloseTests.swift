import Foundation
import Testing
@testable import BrowserCore

@Suite("Forget a site when it's closed")
struct ForgetOnCloseTests {
    @Test func sitesByRegistrableDomain() {
        #expect(ForgetOnClose.site(for: URL(string: "https://accounts.shop.example.co.uk/login")) == "example.co.uk")
        #expect(ForgetOnClose.site(for: URL(string: "https://www.Shop.example/")) == "shop.example")
        #expect(ForgetOnClose.site(for: URL(string: "https://alice.github.io/")) == "alice.github.io")
        #expect(ForgetOnClose.site(for: URL(string: "about:blank")) == nil)
        #expect(ForgetOnClose.site(for: nil) == nil)
    }

    @Test func cookieAndRecordNames() {
        let sites: Set = ["shop.example"]
        #expect(ForgetOnClose.covers(domain: ".shop.example", in: sites))
        #expect(ForgetOnClose.covers(domain: "accounts.shop.example", in: sites))
        #expect(!ForgetOnClose.covers(domain: "example", in: sites))
        #expect(!ForgetOnClose.covers(domain: "notshop.example", in: sites))
        #expect(!ForgetOnClose.covers(domain: "bob.github.io", in: ["alice.github.io"]))
        #expect(!ForgetOnClose.covers(domain: ".", in: sites))
    }

    @Test func onlyWhenNoTabIsOnTheSite() {
        let list: Set = ["shop.example", "health.example"]
        let pending: Set = ["shop.example", "health.example", "news.example"]
        let open = [URL(string: "https://cart.shop.example/checkout")!, URL(string: "https://news.example/")!]
        // shop is still open; news isn't on the list.
        #expect(ForgetOnClose.due(pending, list: list, open: open) == ["health.example"])
        #expect(ForgetOnClose.due(pending, list: list, open: []) == list)
        #expect(ForgetOnClose.due([], list: list, open: []).isEmpty)
    }

    @Test func savedWithTheSettings() throws {
        var settings = BrowserSettings()
        settings.forgetOnCloseSites = ["shop.example"]
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.forgetOnCloseSites == ["shop.example"])
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).forgetOnCloseSites.isEmpty)
    }
}
