import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// HTTPS-only in a real web view: http:// loads go to https://, and only the warning page's own link can
/// let a site load over plain HTTP.
@MainActor
@Suite("HTTPS-only in WebKit", .serialized)
struct HTTPSOnlyWebTests {
    func settle(_ webView: WKWebView, until done: () -> Bool = { false }) async throws {
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<150 where webView.isLoading || !done() { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(200))
    }

    @Test func plainHTTPIsTriedOverHTTPS() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        // .invalid never resolves, so this ends on the normal error page at the address that was tried.
        controller.load(URL(string: "http://wisp-https-test.invalid/page")!)
        try await settle(controller.ensureWebView()) { controller.tab.url?.scheme == "https" }
        #expect(controller.tab.url?.absoluteString == "https://wisp-https-test.invalid/page")

        profile.httpsOnly = false
        controller.load(URL(string: "http://wisp-https-test.invalid/other")!)
        try await settle(controller.ensureWebView())
        #expect(controller.tab.url?.scheme == "http")
    }

    @Test func onlyTheWarningPageCanContinueOverHTTP() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        let address = URL(string: "http://plain.invalid/")!
        controller.showHTTPFallback(for: address)
        try await settle(webView)
        #expect(webView.title?.hasPrefix("Not secure") == true)
        #expect(webView.url == address)

        // A guessed link (as any page could try) does nothing.
        _ = try? await webView.evaluateJavaScript("location.href = 'wisp-internal://continue-http/guess'; 1")
        try await settle(webView)
        #expect(profile.httpAllowedHosts.isEmpty)

        _ = try await webView.evaluateJavaScript("document.getElementById('continue').click(); 1")
        try await settle(webView) { !profile.httpAllowedHosts.isEmpty }
        #expect(profile.httpAllowedHosts == ["plain.invalid"])
        #expect(controller.tab.url?.scheme == "http")
    }
}
