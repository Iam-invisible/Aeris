import AppKit
import BrowserCore
import DesignSystem
import Passwords
import Testing
import WebEngine
import WebKit
@testable import Shell

/// Exercise real browser chrome with fresh defaults, a nonpersistent profile and a disposable vault.
@MainActor
@Suite("Release window checks", .serialized)
struct ReleaseWindowTests {
    @Test func commandBarAndRewind() async throws {
        _ = NSApplication.shared
        let suite = "WindowTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let profile = WebProfile.makePrivate()
        let model = BrowserWindowModel(profileForSpace: { _ in profile }, settings: SettingsStore(defaults: defaults), library: Library())
        let browser = BrowserWindowController(model: model, frame: CGRect(x: -3000, y: -3000, width: 900, height: 650))
        let window = try #require(browser.window)
        defer { window.orderOut(nil); model.tearDownAll() }
        let tab = BrowserTab(title: "Test")
        model.store.add(tab)
        let web = model.controller(for: tab).ensureWebView()
        let url = URL(string: "https://form.test/login")!
        web.loadSimulatedRequest(URLRequest(url: url), responseHTML: "<form><input type=password></form>")
        window.orderFrontRegardless()
        for _ in 0..<300 where web.isLoading || web.window == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(web.window === window)
        let vault = PasswordVault(fileURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
                                  key: { .init(size: .bits256) })
        let manager = PasswordManager(vault: vault)
        manager.allowsSuggestions = { _ in model.allowsPasswordSuggestions }
        defer { manager.close() }
        let focus = AutofillEvent.focus(.newPassword, rect: .zero, username: "")
        #expect(manager.handle(focus, in: web, url: url))
        model.presentCommandBar(.currentTab)
        await manager.load()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!manager.handle(focus, in: web, url: url))
        #expect(!manager.handle(.key(.down), in: web, url: url))
        model.dismissCommandBar()
        #expect(manager.handle(focus, in: web, url: url))
        #expect(manager.handle(.key(.down), in: web, url: url))
        model.presentCommandBar(.newTab)
        #expect(!(window.childWindows ?? []).contains { $0 is NSPanel && $0.isVisible })
        #expect(!manager.handle(focus, in: web, url: url))
        model.dismissCommandBar()
        _ = try await web.evaluateJavaScript("document.querySelector('input').value='demo'")
        #expect(await model.mayLoseInput(tab))
        #expect(model.displacedTabs(by: nil).contains { $0.id == tab.id })
        let same = model.snapshot()
        var changed = same
        changed.spaces?[0].tabs[0].url = URL(string: "https://form.test/earlier")
        #expect(model.displacedTabs(by: changed).contains { $0.id == tab.id })
        #expect(!model.displacedTabs(by: same).contains { $0.id == tab.id })
        model.goBack(to: same)
        #expect(model.liveWebView(for: tab.id) === web)
        #expect(try await web.evaluateJavaScript("document.querySelector('input').value.length") as? Int == 4)
        model.beginNewSpace()
        for _ in 0..<100 where !WispSheetState.isPresent(in: window) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(WispSheetState.isPresent(in: window))
        model.spaceEditor = nil
        for _ in 0..<100 where WispSheetState.isPresent(in: window) { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!WispSheetState.isPresent(in: window))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_LIVE_SMOKE"] == "1"), arguments: [false, true])
    func releaseWebsiteForm(login: Bool) async throws {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let content = config.userContentController
        content.addUserScript(PasswordAutofillScript.userScript())
        var focused = false
        let handler = AutofillMessageHandler { event, _, _ in
            if case .focus = event { focused = true }
            return false
        }
        content.addScriptMessageHandler(handler, contentWorld: PasswordAutofillScript.world, name: PasswordAutofillScript.handlerName)
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 1100, height: 800),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let web = WKWebView(frame: window.contentLayoutRect, configuration: config)
        window.contentView = web
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        window.makeFirstResponder(web)
        let url = URL(string: login ? "https://the-internet.herokuapp.com/login"
                                    : "https://www.selenium.dev/selenium/web/web-form.html")!
        web.load(URLRequest(url: url, timeoutInterval: 15))
        for _ in 0..<400 where web.isLoading { try await Task.sleep(for: .milliseconds(50)) }
        try #require(web.url == url && web.title == (login ? "The Internet" : "Web form"))
        _ = try await web.evaluateJavaScript("document.querySelector('input[type=password]').focus()")
        for _ in 0..<50 where !focused { try await Task.sleep(for: .milliseconds(40)) }
        #expect(focused)
        #expect(await PasswordAutofillScript.fill(username: login ? "demo" : nil, password: "test-only", in: web))
        #expect(try await web.evaluateJavaScript("document.querySelector('input[type=password]').value === 'test-only'") as? Bool == true)
        if login {
            #expect(try await web.evaluateJavaScript("document.querySelector('#username').value") as? String == "demo")
            #expect(web.url == url)
            return
        }
        let controls = try #require(await PageActionsScript.controls(in: web))
        let input = try #require(PageControlMatcher.best(for: "Text input", purpose: .fill, in: controls))
        #expect(await PageActionsScript.fill(input, text: "Wisp demo", submit: false, in: web) == .done)
        #expect(try await web.evaluateJavaScript("document.querySelector('#my-text-id').value") as? String == "Wisp demo")
        #expect(web.url == url)
    }
}
