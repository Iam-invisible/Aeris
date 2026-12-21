import Foundation
import Testing
@testable import BrowserCore

@Suite("Proxy settings")
struct ProxyServerTests {
    @Test func readsPastedAddresses() throws {
        let plain = try #require(ProxyServer.parse("proxy.example:3128", defaultKind: .http))
        #expect(plain.server.kind == .http && plain.server.host == "proxy.example" && plain.server.port == 3128)
        #expect(plain.password == nil)

        let socks = try #require(ProxyServer.parse("socks5h://me:p%40ss@10.0.0.2:1080"))
        #expect(socks.server.kind == .socks5 && socks.server.host == "10.0.0.2" && socks.server.port == 1080)
        #expect(socks.server.username == "me" && socks.server.hasPassword)
        #expect(socks.password == "p@ss")

        let https = try #require(ProxyServer.parse("https://secure.example/"))
        #expect(https.server.kind == .https && https.server.port == 443)

        let v6 = try #require(ProxyServer.parse("[::1]:9050"))
        #expect(v6.server.host == "::1" && v6.server.port == 9050 && v6.server.address == "[::1]:9050")

        let bare = try #require(ProxyServer.parse("proxy.example"))
        #expect(bare.server.port == 1080) // SOCKS5's usual port

        #expect(ProxyServer.parse("ftp://proxy.example") == nil)
        #expect(ProxyServer.parse("proxy.example:99999") == nil)
        #expect(ProxyServer.parse("proxy.example:port") == nil)
        #expect(ProxyServer.parse("   ") == nil)
    }

    @Test func explainsWhatsWrong() {
        #expect(ProxyServer.problem(host: "", port: 80) == "Enter the proxy's server.")
        #expect(ProxyServer.problem(host: "a b", port: 80) != nil)
        #expect(ProxyServer.problem(host: "proxy.example", port: nil) == "Enter the proxy's port.")
        #expect(ProxyServer.problem(host: "proxy.example", port: 0) != nil)
        #expect(ProxyServer.problem(host: "proxy.example", port: 8080) == nil)
    }

    @Test func namesTorBrowser() {
        #expect(ProxyServer.torBrowser().isTorBrowser)
        #expect(ProxyServer.torBrowser().summary == "Tor Browser")
        #expect(ProxyServer(kind: .socks5, host: "localhost", port: 9150).isTorBrowser)
        #expect(!ProxyServer(kind: .http, host: "127.0.0.1", port: 9150).isTorBrowser)
        #expect(ProxyServer(kind: .http, host: "proxy.example", port: 3128).summary == "HTTP proxy.example:3128")
    }

    @Test func aSpaceWithItsOwnCookiesHasItsOwnProxy() {
        var settings = BrowserSettings()
        let work = ProxyServer(kind: .socks5, host: "work.example", port: 1080)
        let shared = ProxyServer.torBrowser()
        var own = Space(name: "Work", isolatesData: true)
        own.proxy = work
        var plain = Space(name: "Home")
        plain.proxy = work // ignored: it shares cookies, so it shares the proxy
        settings.spaces = [plain, own]
        #expect(settings.proxy(for: own) == work)
        #expect(settings.proxy(for: plain) == nil)
        settings.proxy = shared
        #expect(settings.proxy(for: plain) == shared)
        #expect(settings.proxy(for: own) == work)
        #expect(settings.spacesUsingSharedProxy.map(\.name) == ["Home"])
    }

    @Test func savesAndReadsProxies() throws {
        var settings = BrowserSettings()
        var space = Space(name: "Work", isolatesData: true)
        space.proxy = ProxyServer(kind: .https, host: "secure.example", port: 443, username: "me", hasPassword: true)
        settings.spaces = [space]
        settings.proxy = .torBrowser()
        let data = try JSONEncoder().encode(settings)
        #expect(!String(decoding: data, as: UTF8.self).contains("password\""))
        let read = try JSONDecoder().decode(BrowserSettings.self, from: data)
        #expect(read.proxy == settings.proxy)
        #expect(read.spaces.first?.proxy == space.proxy)
        // Settings from before proxies have none.
        let old = try JSONDecoder().decode(Space.self, from: Data(#"{"id":"\#(UUID().uuidString)","name":"Old","icon":"wisp.home"}"#.utf8))
        #expect(old.proxy == nil)
    }

    @Test func wordsTestResults() {
        #expect(ProxyCheck.result(status: 200, errorCode: nil) == .works)
        #expect(ProxyCheck.result(status: 407, errorCode: nil) == .needsSignIn)
        #expect(ProxyCheck.result(status: 502, errorCode: nil) == .failed(code: 502))
        #expect(ProxyCheck.result(status: nil, errorCode: URLError.cannotConnectToHost.rawValue) == .cantConnect)
        #expect(ProxyCheck.result(status: nil, errorCode: URLError.timedOut.rawValue) == .noAnswer)
        #expect(ProxyCheck.result(status: nil, errorCode: URLError.userAuthenticationRequired.rawValue) == .needsSignIn)
        #expect(ProxyCheck.works.isSuccess && !ProxyCheck.cantConnect.isSuccess)
    }
}
