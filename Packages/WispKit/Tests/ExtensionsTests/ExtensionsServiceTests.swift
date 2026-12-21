import AppKit
import BrowserCore
import Foundation
import Testing
import WebKit
@testable import Extensions

/// The smallest window and tab WebKit needs to know a page is a tab.
@MainActor
final class TestTab: NSObject, WKWebExtensionTab {
    let webView: WKWebView
    weak var window: TestWindow?
    init(webView: WKWebView) { self.webView = webView }
    func webView(for context: WKWebExtensionContext) -> WKWebView? { webView }
    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { window }
}

@MainActor
final class TestWindow: NSObject, WKWebExtensionWindow {
    var tabs: [TestTab] = []
    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { tabs }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { tabs.first }
}

@MainActor
final class TestDelegate: NSObject, WKWebExtensionControllerDelegate {
    let window = TestWindow()
    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] { [window] }
    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? { window }
}

/// Real WebKit: an unpacked extension installed through the service runs its content script on a page,
/// stops when turned off, and is forgotten when removed.
@MainActor
@Suite("Extensions in WebKit")
struct ExtensionsServiceTests {
    func makeExtension() throws -> URL {
        try TestCRX.folder(files: [
            "manifest.json": """
            {"manifest_version": 3, "name": "Marker", "version": "1.2",
             "permissions": ["storage"],
             "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}]}
            """,
            "content.js": """
            document.documentElement.dataset.marked = 'yes'; document.title = 'marked';
            chrome.storage.local.get('theme', (items) => { document.documentElement.dataset.stored = 'answered'; });
            """,
        ])
    }

    func page(_ controller: WKWebExtensionController, delegate: TestDelegate,
              store: WKWebsiteDataStore? = nil) async throws -> WKWebView {
        let server = try await TestHTTPServer()
        defer { server.stop() }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = store ?? controller.configuration.defaultWebsiteDataStore
        configuration.webExtensionController = controller
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        let tab = TestTab(webView: webView)
        tab.window = delegate.window
        delegate.window.tabs.append(tab)
        controller.didOpenTab(tab)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        webView.load(URLRequest(url: server.url))
        for _ in 0..<200 where webView.isLoading || webView.url == nil { try await Task.sleep(for: .milliseconds(20)) }
        return webView
    }

    func marked(_ webView: WKWebView) async throws -> String? {
        for _ in 0..<50 {
            if let value = try await webView.evaluateJavaScript("document.documentElement.dataset.marked") as? String {
                return value
            }
            try await Task.sleep(for: .milliseconds(40))
        }
        return nil
    }

    func dataset(_ webView: WKWebView, _ key: String) async throws -> String? {
        for _ in 0..<75 {
            if let value = try await webView.evaluateJavaScript("document.documentElement.dataset.\(key)") as? String {
                return value
            }
            try await Task.sleep(for: .milliseconds(40))
        }
        return nil
    }

    /// `chrome.storage` answers content scripts (JSON Formatter waits on it before styling the page).
    @Test(arguments: [false, true])
    func storageAnswersContentScripts(persistent: Bool) async throws {
        let folder = try makeExtension()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ext-root-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: root)
        }
        let service = ExtensionsService(root: root, persistent: persistent)
        let delegate = TestDelegate()
        service.onControllerCreated = { controller in
            controller.delegate = delegate
            controller.didOpenWindow(delegate.window)
        }
        let prepared = try await service.prepareFolderInstall(folder)
        await service.finishInstall(prepared)
        let controller = try #require(service.controller)
        let webView = try await page(controller, delegate: delegate)
        #expect(try await marked(webView) == "yes")
        #expect(try await dataset(webView, "stored") == "answered")
        webView.window?.close()
        await service.remove(prepared.id)
    }

    /// A background that listens to an event WebKit doesn't have (Vimium does this when it starts) loads
    /// once Wisp's compatibility shim is in, and answers its content script.
    @Test(arguments: [false, true])
    func compatShimLetsBackgroundsStart(module: Bool) async throws {
        let folder = try TestCRX.folder(files: [
            "manifest.json": """
            {"manifest_version": 3, "name": "Listener", "version": "1.0", "description": "Test", "permissions": ["webNavigation"],
             "background": {"service_worker": "bg.js"\(module ? ", \"type\": \"module\"" : "")},
             "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}]}
            """,
            "bg.js": """
            chrome.webNavigation.onHistoryStateUpdated.addListener(() => {});
            chrome.runtime.onMessage.addListener((message, sender, reply) => { reply('pong'); });
            """,
            "content.js": """
            chrome.runtime.sendMessage('ping').then(answer => { document.documentElement.dataset.marked = String(answer); });
            """,
        ])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ext-root-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: root)
        }
        ExtensionArchive.addCompatShim(to: folder)
        let service = ExtensionsService(root: root, persistent: false)
        let delegate = TestDelegate()
        service.onControllerCreated = { controller in
            controller.delegate = delegate
            controller.didOpenWindow(delegate.window)
        }
        let prepared = try await service.prepareFolderInstall(folder)
        await service.finishInstall(prepared)
        let controller = try #require(service.controller)
        let webView = try await page(controller, delegate: delegate)
        #expect(try await marked(webView) == "pong")
        #expect(service.contexts[prepared.id]?.errors.isEmpty == true)
        webView.window?.close()
        await service.remove(prepared.id)
    }

    /// Extensions' own pages say they're Safari, like tabs do. Bitwarden's background stops at startup when
    /// the user agent names neither Safari nor Chrome.
    @Test func backgroundsSeeTheBrowserName() async throws {
        let folder = try TestCRX.folder(files: [
            "manifest.json": """
            {"manifest_version": 3, "name": "Sniffer", "version": "1.0", "description": "Test",
             "background": {"service_worker": "bg.js"},
             "content_scripts": [{"matches": ["http://127.0.0.1/*"], "js": ["content.js"], "run_at": "document_end"}]}
            """,
            "bg.js": """
            chrome.runtime.onMessage.addListener((message, sender, reply) => { reply(navigator.userAgent); });
            """,
            "content.js": """
            chrome.runtime.sendMessage('ua').then(answer => { document.documentElement.dataset.marked = String(answer); });
            """,
        ])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ext-root-\(UUID().uuidString)")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: root)
        }
        let service = ExtensionsService(root: root, persistent: false, applicationNameForUserAgent: "Version/26.0 Safari/605.1.15")
        let delegate = TestDelegate()
        service.onControllerCreated = { controller in
            controller.delegate = delegate
            controller.didOpenWindow(delegate.window)
        }
        let prepared = try await service.prepareFolderInstall(folder)
        await service.finishInstall(prepared)
        let controller = try #require(service.controller)
        let webView = try await page(controller, delegate: delegate)
        #expect(try await marked(webView)?.hasSuffix(" Version/26.0 Safari/605.1.15") == true)
        webView.window?.close()
        await service.remove(prepared.id)
    }

    @Test func installRunRemove() async throws {
        let folder = try makeExtension()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ext-root-\(UUID().uuidString)")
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
        #expect(service.controller == nil) // nothing until something is installed

        let prepared = try await service.prepareFolderInstall(folder)
        #expect(prepared.name == "Marker")
        #expect(prepared.permissionLines == ["Read and change your data on 127.0.0.1"])
        await service.finishInstall(prepared)
        let controller = try #require(service.controller)
        #expect(service.contexts[prepared.id] != nil)
        #expect(service.records.first?.grantedSites == ["http://127.0.0.1/*"])

        let webView = try await page(controller, delegate: delegate)
        #expect(try await marked(webView) == "yes")

        // A Space with its own cookies (a separate store on disk) gets content scripts too.
        let spaceID = UUID()
        let spacePage = try await page(controller, delegate: delegate, store: WKWebsiteDataStore(forIdentifier: spaceID))
        #expect(try await marked(spacePage) == "yes")

        // A private window's in-memory store doesn't, until the user allows the extension there.
        let privatePage = try await page(controller, delegate: delegate, store: .nonPersistent())
        #expect(try await marked(privatePage) == nil)
        service.setAllowsPrivateWindows(prepared.id, true)
        let allowedPrivatePage = try await page(controller, delegate: delegate, store: .nonPersistent())
        #expect(try await marked(allowedPrivatePage) == "yes")
        for view in [webView, spacePage, privatePage, allowedPrivatePage] { view.window?.close() }

        // A second service reading the same folder sees the install (it's saved).
        #expect(ExtensionsService(root: root, persistent: false).records.map(\.id) == [prepared.id])

        await service.setEnabled(prepared.id, false)
        #expect(service.contexts.isEmpty)
        let afterOff = try await page(controller, delegate: delegate)
        #expect(try await marked(afterOff) == nil)

        await service.remove(prepared.id)
        #expect(service.records.isEmpty)
        try? await Task.sleep(for: .milliseconds(300))
        try? await WKWebsiteDataStore.remove(forIdentifier: spaceID)
    }
}
