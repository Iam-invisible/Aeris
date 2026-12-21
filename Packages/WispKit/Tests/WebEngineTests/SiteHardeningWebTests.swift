import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// A site's hardening level in a real web view: Lockdown turns off WebKit's complex features for that site only,
/// hardened pages run in a process of their own, and other sites stay as they were.
@MainActor
@Suite("Site hardening in WebKit", .serialized)
struct SiteHardeningWebTests {
    func settle(_ webView: WKWebView, until done: () -> Bool = { false }) async throws {
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<250 where webView.isLoading || !done() { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(150))
    }

    /// The test proxy answers every http:// name with a page, so each `.test` name is a site of its own.
    func tab(hardening: SiteHardening, proxy: TestProxyServer) -> (TabWebController, WKWebView) {
        let profile = WebProfile(id: "harden-\(UUID().uuidString)", isPrivate: true, dataStore: .nonPersistent())
        profile.httpsOnly = false
        profile.setProxy(ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port), password: nil)
        profile.hardening = hardening
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        return (controller, controller.ensureWebView())
    }

    /// What Lockdown turns off, as the page sees it.
    struct Features: Decodable, Equatable { var webGL: Bool; var webAssembly: Bool }

    func features(loading url: String, in tab: (TabWebController, WKWebView)) async throws -> Features {
        let (controller, webView) = tab
        controller.load(URL(string: url)!)
        try await settle(webView) { webView.url?.host() == URL(string: url)!.host() && webView.title == "Through the proxy" }
        #expect(webView.title == "Through the proxy", "\(url) didn't load")
        let json = try await webView.evaluateJavaScript("""
            JSON.stringify({webGL: !!document.createElement('canvas').getContext('webgl'),
                            webAssembly: typeof WebAssembly === 'object'})
            """) as? String ?? "{}"
        return try JSONDecoder().decode(Features.self, from: Data(json.utf8))
    }

    static let everything = Features(webGL: true, webAssembly: true)
    static let lockedDown = Features(webGL: false, webAssembly: false)

    @Test func lockdownCoversTheSiteAndItsSubdomainsOnly() async throws {
        try #require(!SiteHardeningWebKit.isSystemLockdownOn, "this Mac is in Lockdown Mode, so every site is")
        let proxy = try await TestProxyServer(.socks5, keepAlive: true)
        defer { proxy.stop() }
        let hardening = SiteHardening(sites: ["locked.test": .lockdown])
        #expect(try await features(loading: "http://locked.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.lockedDown)
        #expect(try await features(loading: "http://www.locked.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.lockedDown)
        #expect(try await features(loading: "http://free.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.everything)
    }

    @Test func oneTabChangesLevelWithTheSite() async throws {
        try #require(!SiteHardeningWebKit.isSystemLockdownOn)
        let proxy = try await TestProxyServer(.socks5, keepAlive: true)
        defer { proxy.stop() }
        let tab = tab(hardening: SiteHardening(sites: ["locked.test": .lockdown]), proxy: proxy)
        #expect(try await features(loading: "http://free.test/", in: tab) == Self.everything)
        #expect(try await features(loading: "http://locked.test/", in: tab) == Self.lockedDown)
        #expect(try await features(loading: "http://free.test/again", in: tab) == Self.everything)
    }

    @Test func lockdownForEverySiteExceptOne() async throws {
        try #require(!SiteHardeningWebKit.isSystemLockdownOn)
        let proxy = try await TestProxyServer(.socks5, keepAlive: true)
        defer { proxy.stop() }
        let hardening = SiteHardening(everySite: .lockdown, sites: ["trusted.test": .standard])
        #expect(try await features(loading: "http://any.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.lockedDown)
        #expect(try await features(loading: "http://trusted.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.everything)
    }

    /// Hardened mode turns the JIT off and adds memory protection; a page can't see either, so this checks the page
    /// still loads and keeps its features, and that WebKit is asked for it.
    @Test func hardenedPagesWorkAsUsual() async throws {
        try #require(!SiteHardeningWebKit.isSystemLockdownOn)
        let proxy = try await TestProxyServer(.socks5, keepAlive: true)
        defer { proxy.stop() }
        let hardening = SiteHardening(everySite: .hardened)
        #expect(try await features(loading: "http://hard.test/", in: tab(hardening: hardening, proxy: proxy)) == Self.everything)
    }

    @Test func preferencesAskWebKitForTheLevel() {
        let standard = WKWebpagePreferences()
        SiteHardeningWebKit.apply(.standard, to: standard)
        #expect(standard.isLockdownModeEnabled == SiteHardeningWebKit.isSystemLockdownOn)
        let locked = WKWebpagePreferences()
        SiteHardeningWebKit.apply(.lockdown, to: locked)
        #expect(locked.isLockdownModeEnabled)
        if #available(macOS 26.4, *) {
            #expect(standard.securityRestrictionMode == .none)
            let hardened = WKWebpagePreferences()
            SiteHardeningWebKit.apply(.hardened, to: hardened)
            #expect(hardened.securityRestrictionMode == .maximizeCompatibility)
            #expect(!hardened.isLockdownModeEnabled || SiteHardeningWebKit.isSystemLockdownOn)
        }
    }
}
