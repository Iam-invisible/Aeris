import BrowserCore
import Testing
import WebKit
@testable import DarkMode

/// The real Dark Reader engine in a real (off-screen) WKWebView.
@MainActor
@Suite("Dark mode")
struct DarkModeTests {
    private func load(host: String, script: WKUserScript?) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if let script { configuration.userContentController.addUserScript(script) }
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let html = "<html><head><style>body { background: #ffffff; color: #111111 }</style></head><body><p>Hello</p></body></html>"
        webView.loadHTMLString(html, baseURL: URL(string: "https://\(host)/")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(400))
        return webView
    }

    /// Red channel of the body's computed background (255 = white page).
    private func backgroundRed(_ webView: WKWebView) async throws -> Int {
        let value = try await webView.evaluateJavaScript("""
        (() => { const m = getComputedStyle(document.body).backgroundColor.match(/\\d+/g); return m ? Number(m[0]) : -1; })()
        """)
        return (value as? Int) ?? -1
    }

    @Test func noScriptWhenOff() {
        #expect(DarkModeScript.userScript(mode: .off, offSites: []) == nil)
    }

    @Test func turnsAPageDark() async throws {
        let webView = try await load(host: "bright.test", script: DarkModeScript.userScript(mode: .always, offSites: []))
        #expect(try await backgroundRed(webView) < 80)
    }

    @Test func leavesSitesTheUserTurnedOff() async throws {
        let script = DarkModeScript.userScript(mode: .always, offSites: ["bright.test"])
        let webView = try await load(host: "www.bright.test", script: script)
        #expect(try await backgroundRed(webView) == 255)
    }

    @Test func updatesAnOpenPage() async throws {
        let webView = try await load(host: "bright.test", script: nil)
        #expect(try await backgroundRed(webView) == 255)
        await DarkModeScript.update(webView, mode: .always, offSites: [])
        try await Task.sleep(for: .milliseconds(400))
        #expect(try await backgroundRed(webView) < 80)
        await DarkModeScript.update(webView, mode: .off, offSites: [])
        try await Task.sleep(for: .milliseconds(200))
        #expect(try await backgroundRed(webView) == 255)
    }
}
