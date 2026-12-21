import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Scriptlets in a real web view: they run before the page's own scripts, only on the sites their filters
/// name, and not where Shields are off.
@MainActor
@Suite("Scriptlets in WebKit", .serialized)
struct ScriptletWebTests {
    static let filters = """
    shop.test##+js(set, adsBlocked, false)
    shop.test##+js(aopr, detector)
    shop.test##+js(nostif, results.timer)
    shop.test##+js(no-fetch-if, ads.example)
    shop.test##+js(aeld, message, adblockCheck)
    shop.test##+js(json-prune, ads)
    shop.test##+js(nowoif)
    shop.test##+js(ra, onclick, #promo)
    shop.test##+js(set-local-storage-item, consent, accepted)
    shop.test##+js(nano-stb, results.slow, 5000, 0.001)
    shop.test##+js(acs, document.write, adblock)
    shop.test##+js(href-sanitizer, a#out, ?url)
    """

    static let page = """
    <!doctype html><title>Shop</title>
    <div id="promo" onclick="void 0">Promo</div>
    <a id="out" href="https://track.example/?url=https%3A%2F%2Fdest.example%2Fpage">Out</a>
    <script>
    window.results = {};
    results.constant = String(window.adsBlocked);
    window.adsBlocked = true;
    results.afterWrite = String(window.adsBlocked);
    try { window.detector; results.aopr = 'read'; } catch (e) { results.aopr = 'threw'; }
    setTimeout(() => { results.timer = 'ran'; }, 0);
    setTimeout(() => { results.slow = 'ran'; }, 5000);
    fetch('https://ads.example/check.js').then((r) => r.text()).then((t) => { results.fetch = 'body:' + t; },
                                                                    () => { results.fetch = 'failed'; });
    addEventListener('message', function adblockCheck() { results.aeld = 'ran'; });
    postMessage('ping', '*');
    results.json = JSON.stringify(JSON.parse('{"ads":[1],"keep":1}'));
    results.open = window.open('https://ads.example/pop') ? 'decoy' : 'null';
    results.storage = String(localStorage.getItem('consent'));
    </script>
    <script>/* adblock */ try { document.write; results.acs = 'read'; } catch (e) { results.acs = 'threw'; }</script>
    """

    func makeProfile() async throws -> WebProfile {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        var builder = ContentBlockerListBuilder()
        builder.add(listText: Self.filters)
        let build = builder.build()
        #expect(build.scriptlets.count == 12)
        profile.setShieldsRules([], genericHiding: build.genericHiding, scriptlets: build.scriptlets, version: 1)
        return profile
    }

    func results(on url: String, profile: WebProfile,
                 in existing: TabWebController? = nil) async throws -> [String: String] {
        let controller = existing ?? TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        webView.loadSimulatedRequest(URLRequest(url: URL(string: url)!), responseHTML: Self.page)
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(500))
        let script = """
        JSON.stringify(Object.assign({}, window.results, {
          promo: String(document.getElementById('promo').hasAttribute('onclick')),
          href: document.getElementById('out').href }))
        """
        let json = try #require(try await webView.evaluateJavaScript(script) as? String)
        return try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    }

    @Test func scriptletsRunBeforeThePageOnTheirSitesOnly() async throws {
        let profile = try await makeProfile()
        let shop = try await results(on: "https://www.shop.test/", profile: profile)
        #expect(shop["constant"] == "false")
        #expect(shop["afterWrite"] == "false")
        #expect(shop["aopr"] == "threw")
        #expect(shop["timer"] == nil)
        #expect(shop["slow"] == "ran")
        #expect(shop["fetch"] == "body:")
        #expect(shop["aeld"] == nil)
        #expect(shop["json"] == #"{"keep":1}"#)
        #expect(shop["open"] == "decoy")
        #expect(shop["promo"] == "false")
        #expect(shop["storage"] == "accepted")
        #expect(shop["acs"] == "threw")
        #expect(shop["href"] == "https://dest.example/page")

        let other = try await results(on: "https://other.test/", profile: profile)
        #expect(other["constant"] == "undefined")
        #expect(other["aopr"] == "read")
        #expect(other["timer"] == "ran")
        #expect(other["fetch"] == "failed")
        #expect(other["aeld"] == "ran")
        #expect(other["open"] == "null")
        #expect(other["acs"] == "read")

        // The same tab moving between sites swaps its scriptlets.
        let tab = TabWebController(tab: BrowserTab(), profile: profile)
        #expect(try await results(on: "https://other.test/", profile: profile, in: tab)["aopr"] == "read")
        #expect(try await results(on: "https://shop.test/", profile: profile, in: tab)["aopr"] == "threw")
        #expect(try await results(on: "https://other.test/", profile: profile, in: tab)["aopr"] == "read")

        profile.shieldsOffSites = ["shop.test"]
        let off = try await results(on: "https://shop.test/", profile: profile)
        #expect(off["constant"] == "undefined")
        #expect(off["aopr"] == "read")
    }

    @Test func everyScriptletIsValidJavaScript() async throws {
        let webView = WKWebView()
        webView.loadHTMLString("<!doctype html><title>x</title>", baseURL: URL(string: "https://x.test/"))
        for _ in 0..<100 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(Set(ShieldsScriptlets.library.keys) == ScriptletCall.supportedNames)
        for name in ScriptletCall.supportedNames.sorted() {
            let source = try #require(ShieldsScriptlets.source(for: [ScriptletCall(name: name, args: ["wispTest.x", "1"])]))
            let result = try? await webView.evaluateJavaScript(source + "\n'ok'") as? String
            #expect(result == "ok", "\(name) doesn't parse")
        }
    }
}
