import BrowserCore
import Foundation
import Network
import Testing
import WebKit
@testable import WebEngine

/// Global Privacy Control in a real web view: what the server gets and what the page reads, with the setting
/// on, off, and changed while the tab is open.
@MainActor
@Suite("Global Privacy Control in WebKit", .serialized)
struct GlobalPrivacyControlWebTests {
    /// Remembers whether each path's last request carried `Sec-GPC: 1`.
    private actor Requests {
        private var signals: [String: Bool] = [:]
        func record(_ path: String, _ signal: Bool) { signals[path] = signal }
        func signal(_ path: String) -> Bool? { signals[path] }
    }

    private func serve(_ requests: Requests) async throws -> (NWListener, String) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                let text = String(decoding: data ?? Data(), as: UTF8.self)
                let words = text.split(separator: " ")
                guard words.count > 1 else { return connection.cancel() }
                let path = String(words[1])
                let signal = text.lowercased().contains("\r\nsec-gpc: 1\r\n")
                // Each page has its own frame and fetch, so a cached copy can't stand in for a request.
                let body = path.hasPrefix("/page")
                    ? "<iframe src='/frame\(path.dropFirst(5))'></iframe><script>fetch('/data\(path.dropFirst(5))')</script>" : "ok"
                let reply = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
                Task {
                    await requests.record(path, signal)
                    connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
        }
        listener.start(queue: .global())
        for _ in 0..<250 where (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        let port = try #require(listener.port?.rawValue)
        return (listener, "http://127.0.0.1:\(port)")
    }

    /// Loads page `number` and waits for its frame and its fetch to reach the server.
    private func open(_ number: Int, at base: String, in controller: TabWebController, _ requests: Requests) async throws {
        controller.load(URL(string: "\(base)/page\(number)")!)
        for _ in 0..<500 {
            if await requests.signal("/frame\(number)") != nil, await requests.signal("/data\(number)") != nil,
               !controller.ensureWebView().isLoading { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("page \(number) didn't load")
    }

    private func pageSignal(_ controller: TabWebController) async throws -> Bool {
        try await controller.ensureWebView().callAsyncJavaScript(
            "return navigator.globalPrivacyControl === true", arguments: [:], in: nil, contentWorld: .page) as? Bool ?? false
    }

    @Test func theSignalFollowsTheSetting() async throws {
        #if compiler(>=6.4)
        // Otherwise the checks below would pass without ever seeing WebKit's own signal.
        if #available(macOS 27.0, *) { #expect(GlobalPrivacyControl.isBuiltIn) }
        #endif
        let requests = Requests()
        let (listener, base) = try await serve(requests)
        defer { listener.cancel() }
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController(tab: BrowserTab(), profile: profile)

        // On by default, then off and on again in the same open tab.
        for (number, on) in [(1, true), (2, false), (3, true)] {
            profile.sendsPrivacySignal = on
            try await open(number, at: base, in: controller, requests)
            #expect(try await pageSignal(controller) == on, "page \(number)")
            for kind in ["page", "frame", "data"] {
                // Only WebKit's own signal has the header; the fallback script can't add it.
                #expect(await requests.signal("/\(kind)\(number)") == (on && GlobalPrivacyControl.isBuiltIn), "\(kind) \(number)")
            }
        }
    }

    /// Page watch loads pages in a web view with no tab, so only the configuration's default applies.
    @Test func webViewsWithoutATabSendItToo() async throws {
        let requests = Requests()
        let (listener, base) = try await serve(requests)
        defer { listener.cancel() }
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let webView = profile.makeWebView()
        webView.load(URLRequest(url: URL(string: "\(base)/page1")!))
        for _ in 0..<500 {
            if await requests.signal("/page1") != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(await requests.signal("/page1") == GlobalPrivacyControl.isBuiltIn)
    }

    /// What older macOS versions get, whichever version the tests run on.
    @Test func theFallbackScriptSetsTheValueInEveryFrame() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(GlobalPrivacyControl.userScript())
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        // Read by the page's own first script, so this also checks the timing.
        webView.loadHTMLString("""
        <script>window.early = navigator.globalPrivacyControl</script>
        <iframe srcdoc="<script>parent.framed = navigator.globalPrivacyControl</script>"></iframe>
        """, baseURL: URL(string: "https://site.example/")!)
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        let values = try await webView.callAsyncJavaScript("return [window.early === true, window.framed === true]",
                                                           arguments: [:], in: nil, contentWorld: .page) as? [Bool]
        #expect(values == [true, true])
    }
}
