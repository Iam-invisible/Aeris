import Foundation
import Testing
@testable import BrowserCore

@Suite("HTTPS-only")
struct HTTPSOnlyTests {
    let http = URL(string: "http://example.com/a?b=1#c")!

    @Test func upgradesPublicHTTPAddresses() {
        #expect(HTTPSOnlyState.upgraded(http)?.absoluteString == "https://example.com/a?b=1#c")
        #expect(HTTPSOnlyState.upgraded(URL(string: "http://example.com:80/")!)?.absoluteString == "https://example.com/")
        #expect(HTTPSOnlyState.upgraded(URL(string: "https://example.com/")!) == nil)
        #expect(HTTPSOnlyState.upgraded(URL(string: "about:blank")!) == nil)
    }

    @Test func leavesLocalHostsAlone() {
        for address in ["http://localhost:3000/", "http://router/", "http://192.168.1.1/", "http://[::1]/",
                        "http://printer.local/", "http://app.test/", "http://dev.localhost/", "http://example.com:8080/"] {
            #expect(HTTPSOnlyState.upgraded(URL(string: address)!) == nil, "\(address)")
        }
    }

    @Test func upgradeThenAnswerThenNextPage() {
        var state = HTTPSOnlyState()
        #expect(state.decide(http, allowedHosts: []) == .upgrade(URL(string: "https://example.com/a?b=1#c")!))
        #expect(state.pending == http)
        state.reset() // the server answered over HTTPS
        #expect(state.decide(URL(string: "http://example.com/next")!, allowedHosts: [])
            == .upgrade(URL(string: "https://example.com/next")!))
    }

    @Test func redirectBackToHTTPShowsTheWarning() {
        var state = HTTPSOnlyState()
        _ = state.decide(http, allowedHosts: [])
        // https://example.com/a redirected to http://example.com/a
        #expect(state.decide(http, allowedHosts: []) == .fallback(http))
        #expect(state.pending == nil)
    }

    @Test func hostsBouncingBetweenEachOtherStop() {
        var state = HTTPSOnlyState()
        let a = URL(string: "http://a.com/")!, b = URL(string: "http://www.a.com/")!
        // https://a.com redirects to http://www.a.com, whose https:// redirects back to http://a.com, …
        let decisions = (0..<5).map { state.decide($0.isMultiple(of: 2) ? a : b, allowedHosts: []) }
        #expect(decisions.prefix(4).allSatisfy { if case .upgrade = $0 { true } else { false } })
        #expect(decisions.last == .fallback(a))
    }

    @Test func failuresOfferHTTPUnlessTheyWouldFailAnyway() {
        var state = HTTPSOnlyState()
        _ = state.decide(http, allowedHosts: [])
        #expect(state.failed(code: NSURLErrorServerCertificateUntrusted) == http)
        _ = state.decide(http, allowedHosts: [])
        #expect(state.failed(code: NSURLErrorCannotFindHost) == nil)
        #expect(state.failed(code: NSURLErrorTimedOut) == nil) // nothing pending
    }

    @Test func allowedHostsLoadOverHTTP() {
        var state = HTTPSOnlyState()
        #expect(state.decide(http, allowedHosts: ["example.com"]) == .allow)
    }

    @Test func settingsDefaultOn() throws {
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(decoded.httpsOnly && decoded.fraudWarnings && decoded.globalPrivacyControl)
    }
}

@Suite("Shields stats")
struct ShieldsStatsTests {
    @Test func countsBySite() {
        var stats = ShieldsStats(since: Date(timeIntervalSince1970: 0))
        for host in ["ads.g.doubleclick.net", "doubleclick.net", "x.bbc.co.uk", "pixel.example.com", "10.0.0.1"] {
            stats.record(URL(string: "https://\(host)/p.gif")!)
        }
        #expect(stats.blocked == 5)
        #expect(stats.topSites(1).first?.site == "doubleclick.net")
        #expect(stats.topSites(1).first?.count == 2)
        #expect(Set(stats.sites.keys) == ["doubleclick.net", "bbc.co.uk", "example.com", "10.0.0.1"])
    }

    @Test func staysSmall() {
        var stats = ShieldsStats()
        for i in 0..<1000 { stats.record(URL(string: "https://t\(i).com/")!) }
        #expect(stats.blocked == 1000)
        #expect(stats.sites.count <= 300)
    }
}
