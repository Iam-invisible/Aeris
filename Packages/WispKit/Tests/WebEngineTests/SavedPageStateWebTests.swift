import BrowserCore
import Foundation
import Network
import Testing
import WebKit

/// WebKit's real page states: what Rewind takes out of them, and that WebKit still accepts what's left.
@MainActor
@Suite(.serialized)
struct SavedPageStateWebTests {
    @Test func aCleanedStateHasNoPasswordAndStillRestores() async throws {
        let (listener, base) = try await serve([
            "/start": "<title>Start</title><form id=f method=post action=/session><input name=user value=u1><input type=password name=pw value=TESTSECRET></form>",
        ])
        defer { listener.cancel() }

        let first = makeWebView()
        first.load(URLRequest(url: URL(string: base + "/start")!))
        try await settle(first, at: "/start")
        _ = try await first.evaluateJavaScript("document.getElementById('f').submit(); 1")
        try await settle(first, at: "/session")
        first.load(URLRequest(url: URL(string: base + "/after")!))
        try await settle(first, at: "/after")
        _ = try await first.evaluateJavaScript("scrollTo(0, 900); 1")
        try await Task.sleep(for: .milliseconds(500))

        let state = try #require(first.interactionState as? Data)
        #expect(state.range(of: Data("TESTSECRET".utf8)) != nil, "WebKit no longer keeps sent forms: the cleaning can go")
        let clean = try #require(SavedPageState.cleaned(state))
        #expect(clean.range(of: Data("TESTSECRET".utf8)) == nil)
        #expect(SavedPageState.withoutSentForms(state) == clean) // what the session file gets

        let second = makeWebView()
        second.interactionState = clean
        try await settle(second, at: "/after")
        #expect(second.backForwardList.backList.map(\.url.path) == ["/start"])
        var offset = 0.0
        for _ in 0..<40 where offset < 800 {
            try await Task.sleep(for: .milliseconds(50))
            offset = try await second.evaluateJavaScript("scrollY") as? Double ?? 0
        }
        #expect(offset > 800)
    }

    /// WebKit marks every page with a field in it, touched or not. Only ones you typed in may go, and only in Rewind.
    @Test func pagesWithUntouchedFieldsStayAndTypedOnesGo() async throws {
        let (listener, base) = try await serve([
            "/fields": "<input name=a value=b><select name=s><option>A<option>B</select><input type=checkbox><input type=hidden id=h><script>h.value='x'</script>",
            "/typed": "<form><input id=q name=q><input type=password id=p name=p></form>",
            "/area": "<textarea id=q name=q></textarea>",
            "/search": "<input type=search id=q name=q>",
        ])
        defer { listener.cancel() }
        for path in ["/fields", "/typed", "/area", "/search"] {
            let web = makeWebView()
            web.load(URLRequest(url: URL(string: base + path)!))
            try await settle(web, at: path)
            if path != "/fields" {
                _ = try await web.evaluateJavaScript("q.focus(); document.execCommand('insertText', false, 'TYPEDTEXT'); 1")
            }
            if path == "/typed" {
                _ = try await web.evaluateJavaScript("p.focus(); document.execCommand('insertText', false, 'TYPEDPASS'); 1")
            }
            // WebKit writes the fields down when the page moves on, here within itself, as many sites do.
            _ = try await web.evaluateJavaScript("history.pushState({}, '', '#more'); 1")
            try await Task.sleep(for: .milliseconds(500))
            _ = try await web.evaluateJavaScript("location.href = '/after'; 1")
            try await settle(web, at: "/after")
            let state = try #require(web.interactionState as? Data)
            func has(_ text: String, in data: Data) -> Bool {
                data.range(of: text.data(using: .utf16LittleEndian)!) != nil || data.range(of: Data(text.utf8)) != nil
            }
            #expect(has("WebKit serialized form state", in: state), "\(path): the marker is gone or written differently")
            #expect(!has("TYPEDPASS", in: state), "WebKit keeps unsent passwords now")
            #expect(SavedPageState.withoutSentForms(state) == state)
            let clean = try #require(SavedPageState.cleaned(state))
            #expect(!has("TYPEDTEXT", in: clean), "\(path)")
            #expect(web.backForwardList.backList.count == 2)
            // The text is kept with the page as it was before it moved on within itself.
            #expect(pages(in: clean).contains(base + path) == (path == "/fields"), "\(path)")
            #expect(pages(in: clean).contains(base + path + "#more"), "\(path)")
        }
    }

    /// A page server for these tests. Paths it doesn't know get a long page.
    private func serve(_ pages: [String: String]) async throws -> (NWListener, String) {
        let listener = try NWListener(using: .tcp, on: .any)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self).split(separator: " ")
                guard request.count > 1 else { return connection.cancel() }
                let body = pages[String(request[1])] ?? "<title>Page</title><p style='height:5000px'>page</p>"
                let reply = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .global())
        while (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        return (listener, "http://127.0.0.1:\(listener.port!.rawValue)")
    }

    /// The addresses in a state's back list.
    private func pages(in state: Data) -> [String] {
        let root = try? PropertyListSerialization.propertyList(from: Data(state.dropFirst(4)), format: nil) as? [String: Any]
        let history = root?["SessionHistory"] as? [String: Any]
        return (history?["SessionHistoryEntries"] as? [[String: Any]] ?? []).compactMap { $0["SessionHistoryEntryURL"] as? String }
    }

    private func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
    }

    private func settle(_ webView: WKWebView, at path: String) async throws {
        for _ in 0..<200 {
            if webView.url?.path == path, !webView.isLoading { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        Issue.record("Never got to \(path)")
    }
}
