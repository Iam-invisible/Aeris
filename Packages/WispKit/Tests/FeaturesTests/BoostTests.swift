import AppKit
import Testing
import WebKit
@testable import Boosts
@testable import BrowserCore

/// Boosts on real pages: the page script restyles the right site, updates live, and zapping hides what's
/// clicked and reports a selector that finds it again.
@MainActor
@Suite("Boost scripts")
struct BoostScriptTests {
    private func load(_ body: String, url: String, boosts: [Boost]) async throws -> (WKWebView, NSWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if let script = BoostScript.userScript(boosts: boosts) {
            configuration.userContentController.addUserScript(script)
        }
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 800, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: configuration)
        window.contentView = webView
        window.orderFrontRegardless()
        webView.loadHTMLString("<html><head></head><body>\(body)</body></html>", baseURL: URL(string: url)!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        return (webView, window)
    }

    private func display(_ id: String, in webView: WKWebView) async throws -> String? {
        try await webView.evaluateJavaScript("getComputedStyle(document.getElementById('\(id)')).display") as? String
    }

    private let page = #"<div id="ad">Ad</div><p id="text">Hello</p><ul><li class="x">a</li><li class="x">b</li></ul>"#

    @Test func stylesTheMatchingSiteOnly() async throws {
        let boost = Boost(site: "example.com", hiddenSelectors: ["#ad"])
        let (webView, window) = try await load(page, url: "https://news.example.com/", boosts: [boost])
        defer { window.close() }
        #expect(try await display("ad", in: webView) == "none")
        #expect(try await display("text", in: webView) == "block")

        let (other, otherWindow) = try await load(page, url: "https://example.org/", boosts: [boost])
        defer { otherWindow.close() }
        #expect(try await display("ad", in: other) == "block")
    }

    @Test func updatesAnOpenPage() async throws {
        let (webView, window) = try await load(page, url: "https://example.com/", boosts: [])
        defer { window.close() }
        await BoostScript.update(webView, css: "#text { display: none !important; }")
        #expect(try await display("text", in: webView) == "none")
        await BoostScript.update(webView, css: "")
        #expect(try await display("text", in: webView) == "block")
    }

    @Test func zapHidesTheClickedElementAndReportsItsSelector() async throws {
        let (webView, window) = try await load(page, url: "https://example.com/", boosts: [])
        defer { window.close() }
        async let pick = ZapScript.nextPick(in: webView)
        try await Task.sleep(for: .milliseconds(150))
        _ = try await webView.evaluateJavaScript("document.querySelectorAll('li.x')[1].click()")
        let selector = await pick
        #expect(selector != nil)
        #expect(try await webView.evaluateJavaScript("getComputedStyle(document.querySelectorAll('li.x')[1]).display") as? String == "none")
        // The selector finds that one element again, so the boost hides it on the next visit.
        let count = try await webView.callAsyncJavaScript("return document.querySelectorAll(s).length",
                                                          arguments: ["s": selector ?? ""], contentWorld: .page) as? Int
        #expect(count == 1)
        #expect(BoostCSS.isSafeSelector(selector ?? ""))
    }

    @Test func stoppingZapEndsThePick() async throws {
        let (webView, window) = try await load(page, url: "https://example.com/", boosts: [])
        defer { window.close() }
        async let pick = ZapScript.nextPick(in: webView)
        try await Task.sleep(for: .milliseconds(150))
        await ZapScript.stop(in: webView)
        #expect(await pick == nil)
        #expect(try await display("ad", in: webView) == "block")
    }
}
