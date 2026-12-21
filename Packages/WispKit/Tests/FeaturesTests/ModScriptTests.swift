import AppKit
import Testing
import WebKit
@testable import BrowserCore
@testable import Mods

/// Mods on real pages: the page script adds every-site and matching-site styles, leaves other sites alone, and
/// updates an open page without a reload.
@MainActor
@Suite("Mod scripts")
struct ModScriptTests {
    private func load(url: String, sheets: [String: String]) async throws -> (WKWebView, NSWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if let script = ModScript.userScript(sheets: sheets) {
            configuration.userContentController.addUserScript(script)
        }
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 800, height: 600), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: configuration)
        window.contentView = webView
        window.orderFrontRegardless()
        webView.loadHTMLString(#"<html><head></head><body><p id="text">Hello</p></body></html>"#, baseURL: URL(string: url)!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        return (webView, window)
    }

    private func rootFilter(_ webView: WKWebView) async throws -> String? {
        try await webView.evaluateJavaScript("getComputedStyle(document.documentElement).filter") as? String
    }

    private func textColor(_ webView: WKWebView) async throws -> String? {
        try await webView.evaluateJavaScript("getComputedStyle(document.getElementById('text')).color") as? String
    }

    private let sheets = [
        ModStylesheets.everySite: "html { filter: grayscale(1) !important; }",
        "example.com": "#text { color: rgb(255, 0, 0) !important; }",
    ]

    @Test func stylesEverySiteAndTheMatchingSite() async throws {
        let (webView, window) = try await load(url: "https://www.news.example.com/", sheets: sheets)
        defer { window.close() }
        #expect(try await rootFilter(webView) == "grayscale(1)")
        #expect(try await textColor(webView) == "rgb(255, 0, 0)")

        let (other, otherWindow) = try await load(url: "https://example.org/", sheets: sheets)
        defer { otherWindow.close() }
        #expect(try await rootFilter(other) == "grayscale(1)")
        #expect(try await textColor(other) == "rgb(0, 0, 0)")
    }

    @Test func noSheetsMeansNoScript() {
        #expect(ModScript.userScript(sheets: [:]) == nil)
    }

    @Test func catalogFiltersApplyOnARealPage() async throws {
        let mods = ModCatalog.mods(of: .filter)
        let (webView, window) = try await load(url: "https://example.com/", sheets: [:])
        defer { window.close() }
        for mod in mods {
            await ModScript.update(webView, sheets: ModStylesheets.sheets(for: [mod]))
            let filter = try await rootFilter(webView)
            #expect(filter != nil && filter != "none", "\(mod.id) did nothing")
        }
    }

    @Test func updatesAnOpenPageAndTakesStylesOut() async throws {
        let (webView, window) = try await load(url: "https://example.com/", sheets: [:])
        defer { window.close() }
        #expect(try await rootFilter(webView) == "none")
        await ModScript.update(webView, sheets: sheets)
        #expect(try await rootFilter(webView) == "grayscale(1)")
        #expect(try await textColor(webView) == "rgb(255, 0, 0)")
        await ModScript.update(webView, sheets: [:])
        #expect(try await rootFilter(webView) == "none")
        #expect(try await textColor(webView) == "rgb(0, 0, 0)")
    }
}
