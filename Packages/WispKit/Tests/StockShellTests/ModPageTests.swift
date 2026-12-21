import AppKit
import BrowserCore
import Testing
import WebKit
@testable import StockShell

@MainActor @Suite struct ModPageTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_MOD_TEST_FEED"] != nil))
    func pageEffectsAreReversible() async throws {
        _ = NSApplication.shared
        let path = try #require(ProcessInfo.processInfo.environment["WISP_MOD_TEST_FEED"])
        let feed = try ModFeed.load(Data(contentsOf: URL(filePath: path)))
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = ModFiles(root: root, feed: feed)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 720, height: 480), configuration: config)
        let text = String(repeating: "Some sentences from the sample article, for a reading test. ", count: 20)
        let html = "<title>Article</title><article><p>" + text + "</p></article>"
        let url = try #require(URL(string: "https://example.test/"))
        page.loadSimulatedRequest(URLRequest(url: url), responseHTML: html)
        for _ in 0..<150 {
            if !page.isLoading && page.url == url { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let effects = ModEffects()
        for (id, probe) in [("tool.reader","!!document.querySelector('dialog')"),
                            ("style.still","!!Array.from(document.querySelectorAll('style')).find(e => e.textContent.includes('animation-duration'))"),
                            ("tool.darkMode","!!document.querySelector('style.darkreader')")] {
            let item = try #require(feed.items.first { $0.id == id })
            try await files.install(item)
            let data = try await files.verified(item)
            if item.kind == .action { try await effects.run(item, data: data, page: page) }
            else { try effects.add(item, data: data, pages: [page]) }
            try await Task.sleep(for: .milliseconds(150))
            let enabled = try await page.evaluateJavaScript(probe) as? Bool
            #expect(enabled == true, "Activation for \(id)")
            await effects.remove(item, pages: [page])
            try await files.remove(item)
            let disabled = try await page.evaluateJavaScript(probe) as? Bool
            #expect(disabled == false, "Removal for \(id)")
        }
    }
}
