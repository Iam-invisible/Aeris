import AppKit
import Testing
import WebKit
@testable import Extensions

/// Explicit network smoke test. The temporary extension can only mark the public Selenium test form.
@MainActor
extension ExtensionsServiceTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_LIVE_SMOKE"] == "1"))
    func releaseWebsiteExtension() async throws {
        let folder = try TestCRX.folder(files: [
            "manifest.json": """
            {"manifest_version":3,"name":"Marker","version":"1.0",
             "content_scripts":[{"matches":["https://www.selenium.dev/selenium/web/web-form.html"],"js":["mark.js"],"run_at":"document_end"}]}
            """,
            "mark.js": "if (document.querySelector('h1')) document.documentElement.dataset.marked = 'yes';"
        ])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: root)
        }
        let service = ExtensionsService(root: root, persistent: false)
        let delegate = TestDelegate()
        service.onControllerCreated = { controller in
            controller.delegate = delegate
            controller.didOpenWindow(delegate.window)
        }
        let prepared = try await service.prepareFolderInstall(folder)
        await service.finishInstall(prepared)
        let controller = try #require(service.controller)
        let config = WKWebViewConfiguration()
        config.websiteDataStore = controller.configuration.defaultWebsiteDataStore
        config.webExtensionController = controller
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 400), configuration: config)
        let window = NSWindow(contentRect: web.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = web
        defer { window.orderOut(nil) }
        let tab = TestTab(webView: web)
        tab.window = delegate.window
        delegate.window.tabs.append(tab)
        controller.didOpenTab(tab)
        web.load(URLRequest(url: URL(string: "https://www.selenium.dev/selenium/web/web-form.html")!, timeoutInterval: 15))
        for _ in 0..<400 where web.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        #expect(web.title == "Web form")
        #expect(try await marked(web) == "yes")
        await service.remove(prepared.id)
    }
}
