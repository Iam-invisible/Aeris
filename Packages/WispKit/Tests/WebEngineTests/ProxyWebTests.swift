import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// A Space's proxy in a real web view: pages go through it (SOCKS5 and HTTP CONNECT), names are looked up by
/// the proxy rather than this Mac, a proxy password is sent, Wisp's own fetches for the profile use it too,
/// and a proxy that's down means no page rather than a quiet direct load.
@MainActor
@Suite("Proxy in WebKit", .serialized)
struct ProxyWebTests {
    func settle(_ webView: WKWebView, until done: () -> Bool = { false }) async throws {
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<250 where webView.isLoading || !done() { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(150))
    }

    func profile(through server: ProxyServer?, password: String? = nil) -> WebProfile {
        let profile = WebProfile(id: "proxy-test-\(UUID().uuidString)", isPrivate: true, dataStore: .nonPersistent())
        profile.httpsOnly = false // the test proxy answers plain HTTP
        profile.setProxy(server, password: password)
        return profile
    }

    /// Loads `url` and returns the page's title.
    func title(loading url: String, in profile: WebProfile) async throws -> String? {
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        controller.load(URL(string: url)!)
        try await settle(webView) { webView.title == "Through the proxy" }
        return webView.title
    }

    @Test func socks5CarriesPagesAndLeavesNamesToTheProxy() async throws {
        let proxy = try await TestProxyServer(.socks5)
        defer { proxy.stop() }
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port))
        // .test names never resolve, so a page at all means the proxy, not this Mac, looked it up.
        #expect(try await title(loading: "http://socks-page.test/hello", in: profile) == "Through the proxy")
        #expect(proxy.asks.contains(.init(host: "socks-page.test", byName: true, port: 80)))
    }

    @Test func httpConnectCarriesPages() async throws {
        let proxy = try await TestProxyServer(.httpConnect)
        defer { proxy.stop() }
        let profile = profile(through: ProxyServer(kind: .http, host: "127.0.0.1", port: proxy.port))
        #expect(try await title(loading: "http://connect-page.test/", in: profile) == "Through the proxy")
        #expect(proxy.asks.contains { $0.host == "connect-page.test" && $0.byName })
    }

    @Test func sendsTheProxyPassword() async throws {
        let proxy = try await TestProxyServer(.socks5, credentials: ("wisp", "s3cret"))
        defer { proxy.stop() }
        let server = ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port, username: "wisp", hasPassword: true)
        let wrong = profile(through: server, password: "nope")
        #expect(try await title(loading: "http://signed-in.test/", in: wrong) != "Through the proxy")
        #expect(proxy.asks.isEmpty)
        let right = profile(through: server, password: "s3cret")
        #expect(try await title(loading: "http://signed-in.test/", in: right) == "Through the proxy")
        #expect(!proxy.asks.isEmpty && proxy.asks.allSatisfy { $0.host == "signed-in.test" })
    }

    @Test func aProxyThatsDownMeansNoPage() async throws {
        let proxy = try await TestProxyServer(.socks5)
        let port = proxy.port
        proxy.stop()
        try await Task.sleep(for: .milliseconds(100))
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: port))
        let configuration = try #require(profile.dataStore.proxyConfigurations.first)
        #expect(!configuration.allowFailover)
        #expect(try await title(loading: "http://down.test/", in: profile) != "Through the proxy")
    }

    @Test func wispsOwnFetchesForTheProfileUseTheProxy() async throws {
        let proxy = try await TestProxyServer(.socks5)
        defer { proxy.stop() }
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port))
        let session = try #require(profile.proxiedSession)
        let (data, _) = try await session.data(from: URL(string: "http://icons.test/favicon.ico")!)
        #expect(String(decoding: data, as: UTF8.self) == TestProxyServer.page)
        #expect(proxy.asks.map(\.host) == ["icons.test"])
    }

    @Test func changingTheProxyStopsUsingTheOldOnesConnections() async throws {
        let first = try await TestProxyServer(.socks5, keepAlive: true)
        let second = try await TestProxyServer(.socks5, keepAlive: true)
        defer { first.stop(); second.stop() }
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: first.port))
        #expect(try await title(loading: "http://same-site.test/one", in: profile) == "Through the proxy")
        #expect(first.asks.contains { $0.host == "same-site.test" })
        profile.setProxy(ProxyServer(kind: .socks5, host: "127.0.0.1", port: second.port), password: nil)
        let before = first.asks.count
        #expect(try await title(loading: "http://same-site.test/two", in: profile) == "Through the proxy")
        #expect(second.asks.contains { $0.host == "same-site.test" })
        #expect(first.asks.count == before)
    }

    @Test func turningItOffGoesBackToDirect() async throws {
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: 9))
        #expect(profile.dataStore.proxyConfigurations.count == 1)
        #expect(profile.proxiedSession != nil)
        profile.setProxy(nil, password: nil)
        #expect(profile.dataStore.proxyConfigurations.isEmpty)
        #expect(profile.proxiedSession == nil)
        #expect(profile.proxy == nil)
    }

    /// What Settings' Test button reports, with the errors a real proxy gives.
    func check(_ server: ProxyServer, password: String?) async -> ProxyCheck {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.proxyConfigurations = [WebProfile.proxyConfiguration(for: server, password: password)]
        configuration.timeoutIntervalForRequest = 5
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        do {
            let (_, response) = try await session.data(from: URL(string: "http://check.test/")!)
            return ProxyCheck.result(status: (response as? HTTPURLResponse)?.statusCode, errorCode: nil)
        } catch {
            return ProxyCheck.result(status: nil, errorCode: (error as NSError).code)
        }
    }

    @Test func testButtonExplainsRealFailures() async throws {
        let proxy = try await TestProxyServer(.socks5, credentials: ("wisp", "s3cret"))
        let server = ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port, username: "wisp", hasPassword: true)
        #expect(await check(server, password: "s3cret") == .works)
        #expect(await check(server, password: "nope") == .needsSignIn)
        proxy.stop()
        try await Task.sleep(for: .milliseconds(100))
        #expect(await check(server, password: "s3cret") == .cantConnect)
    }

    @Test func aSiteTheProxyCantReachSaysSo() async throws {
        let proxy = try await TestProxyServer(.socks5, unreachable: true)
        defer { proxy.stop() }
        let profile = profile(through: ProxyServer(kind: .socks5, host: "127.0.0.1", port: proxy.port))
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        controller.load(URL(string: "http://far-away.test/")!)
        try await settle(webView) { webView.title?.hasPrefix("Can't open") == true }
        let text = try await webView.evaluateJavaScript("document.documentElement.innerHTML") as? String ?? ""
        #expect(text.contains("Your proxy couldn't reach this site."))
        #expect(proxy.asks.contains { $0.host == "far-away.test" })
    }

    @Test func errorPagesMentionTheProxy() {
        let down = NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotConnectToHost)
        #expect(TabWebController.proxyMessage(for: down, proxy: .torBrowser()) == "Couldn't connect to your proxy.")
        #expect(TabWebController.proxyMessage(for: down, proxy: nil) == nil)
        #expect(TabWebController.proxyHint(nil).isEmpty)
        #expect(TabWebController.proxyHint(.torBrowser()).contains("Tor Browser is open"))
        #expect(TabWebController.proxyHint(ProxyServer(kind: .http, host: "proxy.example", port: 3128))
            .contains("HTTP proxy.example:3128"))
    }
}
