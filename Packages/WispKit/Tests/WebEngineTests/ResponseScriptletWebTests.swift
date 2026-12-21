import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// The response-editing and trusted scriptlets YouTube's rules use, in a real web view: fetch and XHR bodies,
/// JSON edits, outgoing objects, inline scripts and frames.
@MainActor
@Suite("Response scriptlets in WebKit", .serialized)
struct ResponseScriptletWebTests {
    static let filters = #"""
    shop.test##+js(json-prune-fetch-response, adPlacements playerResponse.adSlots, , propsToMatch, #prune)
    shop.test##+js(json-prune-xhr-response, adPlacements, , propsToMatch, #xprune)
    shop.test##+js(trusted-rpfr, '"adSlots"', '"no_ads"', #replace)
    shop.test##+js(trusted-replace-xhr-response, /"adPlacements.*?("keep")/gms, $1, #xreplace)
    shop.test##+js(json-edit-fetch-response, ..items.*[?.ad], propsToMatch, #edit)
    shop.test##+js(trusted-edit-inbound-object, JSON.stringify, 0, [?.attestationRequest][?.context.client.userAgent*="channel"].context.client[?.clientName=="WEB"]+={"clientScreen":"CHANNEL"})
    shop.test##+js(trusted-edit-inbound-object, JSON.stringify, 0, [?.comment].context.client.userAgent=repl({"regex":"/; (channel|oaeb)\b/"\,"replacement":""}))
    shop.test##+js(json-prune, entries.[-].isAd)
    shop.test##+js(trusted-rpnt, script, /^results\.rpnt = 'original'/, results.rpnt = 'replaced', sedCount, 1, condition, /first|second/)
    shop.test##+js(trusted-prevent-dom-bypass, Node.prototype.appendChild, fetch)
    shop.test##+js(set, yt.a, undefined)
    shop.test##+js(set, yt.b, undefined)
    """#

    static let page = #"""
    <!doctype html><title>Video</title>
    <script>
    window.results = {};
    const url = (obj, tag) => URL.createObjectURL(new Blob([JSON.stringify(obj)], { type: 'application/json' })) + '#' + tag;
    const fetchText = (obj, tag) => fetch(url(obj, tag)).then((r) => r.text(), () => 'error');
    const xhr = (obj, tag, type) => new Promise((resolve) => {
      const request = new XMLHttpRequest();
      request.open('GET', url(obj, tag));
      request.responseType = type;
      request.onload = () => resolve(type === 'json' ? JSON.stringify(request.response) : request.responseText);
      request.onerror = () => resolve('error');
      request.send();
    });
    const ad = { adPlacements: [1], playerResponse: { adSlots: [2], keep: 1 }, keep: 1 };
    Promise.all([
      fetchText(ad, 'prune'), fetchText(ad, 'other'), xhr(ad, 'xprune', ''),
      xhr({ adPlacements: [1], keep: 1 }, 'xreplace', 'json'), fetchText({ adSlots: 1 }, 'replace'),
      fetchText({ items: [{ ad: 1 }, { id: 2 }] }, 'edit'),
    ]).then(([prune, other, xprune, xreplace, replace, edit]) => {
      Object.assign(results, { prune, other, xprune, xreplace, replace, edit, done: 'yes' });
    });
    const request = { attestationRequest: {}, context: { client: { clientName: 'WEB', userAgent: 'Mozilla; channel' } } };
    results.inbound = JSON.stringify(request);
    results.inboundOriginal = String(request.context.client.clientScreen);
    results.inboundOther = JSON.stringify({ context: { client: { clientName: 'WEB', userAgent: 'Mozilla; channel' } } });
    results.repl = JSON.stringify({ comment: 1, context: { client: { userAgent: 'Mozilla (Mac); channel' } } });
    results.entries = JSON.stringify(JSON.parse('{"entries":[{"isAd":true},{"id":1},{"isAd":false}]}'));
    var yt = { a: 1, b: 2, c: 3 };
    results.chain = JSON.stringify(yt);
    </script>
    <script>results.rpnt = 'original'; results.first = results.rpnt;</script>
    <script>results.rpnt = 'original'; results.second = results.rpnt;</script>
    <body><script>
    const frame = document.createElement('iframe');
    document.body.appendChild(frame);
    results.bypass = String(frame.contentWindow.fetch === window.fetch);
    </script></body>
    """#

    func results(on url: String) async throws -> [String: String] {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        var builder = ContentBlockerListBuilder()
        builder.add(listText: Self.filters, trusted: true)
        let build = builder.build()
        #expect(build.scriptlets.count == 12)
        profile.setShieldsRules([], genericHiding: build.genericHiding, scriptlets: build.scriptlets, version: 1)
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        webView.loadSimulatedRequest(URLRequest(url: URL(string: url)!), responseHTML: Self.page)
        for _ in 0..<150 {
            try await Task.sleep(for: .milliseconds(20))
            if (try? await webView.evaluateJavaScript("window.results && window.results.done") as? String) == "yes" { break }
        }
        let json = try #require(try await webView.evaluateJavaScript("JSON.stringify(window.results)") as? String)
        return try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    }

    @Test func editsResponsesRequestsAndScripts() async throws {
        let shop = try await results(on: "https://www.shop.test/watch")
        #expect(shop["prune"] == #"{"playerResponse":{"keep":1},"keep":1}"#)
        #expect(shop["other"] == #"{"adPlacements":[1],"playerResponse":{"adSlots":[2],"keep":1},"keep":1}"#)
        #expect(shop["xprune"] == #"{"playerResponse":{"adSlots":[2],"keep":1},"keep":1}"#)
        #expect(shop["xreplace"] == #"{"keep":1}"#)
        #expect(shop["replace"] == #"{"no_ads":1}"#)
        #expect(shop["edit"] == #"{"items":[{"id":2}]}"#)
        #expect(shop["inbound"]
            == #"{"attestationRequest":{},"context":{"client":{"clientName":"WEB","userAgent":"Mozilla; channel","clientScreen":"CHANNEL"}}}"#)
        #expect(shop["inboundOriginal"] == "undefined")
        #expect(shop["inboundOther"] == #"{"context":{"client":{"clientName":"WEB","userAgent":"Mozilla; channel"}}}"#)
        #expect(shop["repl"] == #"{"comment":1,"context":{"client":{"userAgent":"Mozilla (Mac)"}}}"#)
        #expect(shop["entries"] == #"{"entries":[{"id":1}]}"#)
        #expect(shop["first"] == "replaced")
        #expect(shop["second"] == "original")
        #expect(shop["bypass"] == "true")
        // Two rules under the same not-yet-created object both apply (YouTube's ytInitialPlayerResponse).
        #expect(shop["chain"] == #"{"c":3}"#)

        let other = try await results(on: "https://other.test/watch")
        #expect(other["prune"] == other["other"])
        #expect(other["inbound"]?.contains("clientScreen") == false)
        #expect(other["first"] == "original")
        #expect(other["bypass"] == "false")
        #expect(other["chain"] == #"{"a":1,"b":2,"c":3}"#)
    }

    /// WebKit adds a long inline script in pieces as the page arrives; the rewrite still lands before it runs.
    @Test func rewritesALongInlineScriptThatArrivesInPieces() async throws {
        let profile = WebProfile(id: "chunks", isPrivate: true, dataStore: .nonPersistent())
        var builder = ContentBlockerListBuilder()
        builder.add(listText: #"shop.test##+js(trusted-rpnt, script, /^results\.rpnt = 'original'/, results.rpnt = 'replaced', sedCount, 1, condition, /first/)"#,
                    trusted: true)
        let build = builder.build()
        profile.setShieldsRules([], genericHiding: build.genericHiding, scriptlets: build.scriptlets, version: 1)
        let configuration = profile.makeConfiguration()
        let padding = String(repeating: "/* padding */\n", count: 20_000)
        let handler = ChunkedPageHandler(chunks: [
            "<!doctype html><title>x</title><script>window.results = {};</script><script>results.rpnt = 'original';\n"
                + padding,
            padding + "/* first */ results.first = results.rpnt;</script><p>end</p>",
        ])
        configuration.setURLSchemeHandler(handler, forURLScheme: "wisptest")
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let url = URL(string: "wisptest://www.shop.test/watch")!
        _ = profile.applyShields(for: url, to: webView)
        webView.load(URLRequest(url: url))
        var first: String?
        for _ in 0..<150 where first == nil {
            try await Task.sleep(for: .milliseconds(20))
            first = try? await webView.evaluateJavaScript("window.results && window.results.first") as? String
        }
        #expect(first == "replaced")
    }
}

/// Serves a page in pieces with pauses, like a slow network.
@MainActor
private final class ChunkedPageHandler: NSObject, WKURLSchemeHandler {
    let chunks: [String]

    init(chunks: [String]) { self.chunks = chunks }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        task.didReceive(URLResponse(url: task.request.url!, mimeType: "text/html", expectedContentLength: -1,
                                    textEncodingName: "utf-8"))
        let chunks = chunks
        Task { @MainActor in
            for chunk in chunks {
                task.didReceive(Data(chunk.utf8))
                try? await Task.sleep(for: .milliseconds(200))
            }
            task.didFinish()
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
