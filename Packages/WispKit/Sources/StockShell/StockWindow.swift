import AppKit
import BrowserCore
import Extensions
import SwiftUI
import WebEngine
import WebKit

@MainActor @Observable
final class StockWindow: NSObject, NSWindowDelegate, TabWebControllerDelegate, WKWebExtensionWindow {
    enum Section: String, Identifiable, CaseIterable {
        case welcome = "Welcome", mods = "Mods", settings = "Settings", history = "History", bookmarks = "Bookmarks", downloads = "Downloads"
        var id: String { rawValue }
    }
    unowned let app: StockApplication
    let profile: WebProfile
    let spaceID: UUID?
    let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1160, height: 770),
                        styleMask: [.titled, .resizable, .miniaturizable, .closable], backing: .buffered, defer: true)
    var tabs: [TabWebController] = []
    var current: TabWebController
    var section: Section?
    var panel: (StoreListing, NSViewController)?
    var updatePrompt: UpdatePrompt?
    var keyWindow = false
    func windowDidBecomeKey(_ notification: Notification) { keyWindow = true }
    func windowDidResignKey(_ notification: Notification) { keyWindow = false }

    var error: String?
    var bookmarks: [Bookmark] = []
    var focusRequest = 0
    var finding = false
    var hidden = false
    var address = ""
    var adapters: [UUID: StockTab] = [:]
    var shelf: ModShelf { app.shelf }
    private var sessionKey: String { "wisp.stock.session." + (spaceID?.uuidString ?? "home") }

    init(app: StockApplication, profile: WebProfile, spaceID: UUID?) {
        self.app = app
        self.profile = profile
        self.spaceID = spaceID
        current = TabWebController(tab: BrowserTab(), profile: profile)
        super.init()
        bookmarks = app.bookmarks
        host.isReleasedWhenClosed = false
        host.delegate = self
        host.minSize = NSSize(width: 760, height: 520)
    }

    func show(_ title: String, restoring saved: UpdateSession.Window? = nil) {
        host.title = title
        host.center()
        if let saved {
            for item in saved.tabs {
                let tab = newTab(item.url, background: true).tab
                tab.title = item.title
                tab.isPinned = item.pinned
                tab.pendingInteractionState = item.state
            }
            select(tabs[saved.selected])
            host.setFrame(host.constrainFrameRect(saved.frame, to: host.screen), display: false)
        } else if !profile.isPrivate && (spaceID != nil || app.windows.count == 1),
           let urls = UserDefaults.standard.stringArray(forKey: sessionKey) {
            for value in urls {
                if let url = URL(string: value), ["http", "https"].contains(url.scheme) { newTab(url, background: !tabs.isEmpty) }
            }
        }
        if tabs.isEmpty { newTab() }
        host.contentView = NSHostingView(rootView: BrowserView(model: self))
        host.makeKeyAndOrderFront(nil)
        if saved?.minimized == true { host.miniaturize(nil) }
    }

    func persist() {
        guard !profile.isPrivate, app.windows.first(where: { $0.profile === self.profile }) === self else { return }
        UserDefaults.standard.set(tabs.compactMap { $0.tab.url?.absoluteString }, forKey: sessionKey)
    }

    func windowWillClose(_ notification: Notification) {
        persist()
        if !profile.isPrivate { app.extensions.controller?.didCloseWindow(self) }
        for tab in tabs { tab.tearDown() }
        panel = nil
        host.contentView = nil
        app.windows.removeAll { $0 === self }
        if profile.isPrivate && !app.windows.contains(where: { $0.profile.isPrivate }) { DownloadManager.shared.forgetPrivateDownloads() }
    }

    @discardableResult
    func newTab(_ url: URL? = nil, background: Bool = false, popup: WKWebViewConfiguration? = nil) -> TabWebController {
        let controller = TabWebController(tab: BrowserTab(url: url), profile: profile, popupConfiguration: popup)
        controller.delegate = self
        tabs.append(controller)
        adapters[controller.tab.id] = StockTab(controller, window: self)
        if !profile.isPrivate, let tab = adapters[controller.tab.id] { app.extensions.controller?.didOpenTab(tab) }
        if !background { select(controller) }
        if tabs.count > 1 { shelf.effects.play("tabOpen") }
        return controller
    }

    func select(_ controller: TabWebController) {
        section = nil
        panel = nil
        hidden = false
        current = controller
        address = current.tab.url?.absoluteString ?? ""
        if current.tab.url != nil { current.ensureWebView() } else { focusRequest += 1 }
        if !profile.isPrivate, let tab = adapters[controller.tab.id] { app.extensions.controller?.didActivateTab(tab, previousActiveTab: nil) }
    }

    func close(_ controller: TabWebController) {
        guard let index = tabs.firstIndex(where: { $0 === controller }) else { return }
        if let tab = adapters.removeValue(forKey: controller.tab.id), !profile.isPrivate {
            app.extensions.controller?.didCloseTab(tab, windowIsClosing: false)
        }
        controller.tearDown()
        tabs.remove(at: index)
        shelf.effects.play("tabClose")
        if tabs.isEmpty { host.performClose(nil) }
        else if current === controller { select(tabs[min(index,tabs.count-1)]) }
    }

    func dismiss(_ item: StoreListing) {
        if panel?.0.id == item.id { panel = nil }
        if item.id == "tool.focus" { hidden = false }
    }

    func navigate(_ text: String) {
        if !profile.isPrivate, text.hasPrefix("?"), let item = shelf.activeTools.first(where: { $0.id == "tool.askBar" }) {
            Task { await shelf.open(item, in: self, question: String(text.dropFirst())) }
            return
        }
        let url: URL?
        switch URLInputResolver.resolve(text) {
        case .url(let target): url = target
        case .search(let query):
            let engine = SearchEngine(rawValue: UserDefaults.standard.string(forKey: "stock.engine") ?? "") ?? .google
            url = (profile.isPrivate ? nil : shelf.effects.search(text)) ?? engine.searchURL(for: query)
        case nil: return
        }
        guard let url else { return }
        section = nil
        panel = nil
        current.nextVisitIsTyped = true
        current.load(url)
        address = url.absoluteString
        host.makeFirstResponder(current.webView)
    }

    func command(_ name: String) {
        hidden = false
        switch name {
        case "New tab": newTab()
        case "Close tab": if section != nil { section = nil } else { close(current) }
        case "Reload": current.reload()
        case "Back": current.goBack()
        case "Forward": current.goForward()
        case "Address bar": section = nil; focusRequest += 1
        case "Show controls": finding = false; section = nil
        case "Find": finding = true
        case "Next tab","Previous tab":
            let index = tabs.firstIndex { $0 === current } ?? 0
            select(tabs[(index + tabs.count + (name == "Next tab" ? 1 : -1)) % tabs.count])
        case "Zoom in","Zoom out","Actual size": current.zoom(by: name == "Zoom in" ? 1 : name == "Zoom out" ? -1 : 0)
        case "Bookmark page":
            guard let url = current.tab.url else { return }
            let title = current.tab.displayTitle
            Task {
                do {
                    if let saved = bookmarks.first(where: { $0.url == url }) {
                        try await app.library?.deleteBookmark(id: saved.id)
                    } else { _ = try await app.library?.upsertBookmark(url: url, title: title, isFavorite: false) }
                    await app.refresh()
                } catch { self.error = error.localizedDescription }
            }
        default: section = Section(rawValue: name)
        }
    }

    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {
        newTab(url, background: inBackground).ensureWebView()
    }
    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration, inBackground: Bool) -> WKWebView? {
        newTab(background: inBackground, popup: configuration).ensureWebView()
    }
    func tabControllerDidRequestClose(_ controller: TabWebController) { close(controller) }
    func tabControllerStateDidChange(_ controller: TabWebController) {
        if controller === current { address = controller.tab.url?.absoluteString ?? "" }
    }
    func tabControllerDidFinishPage(_ controller: TabWebController) {
        if !profile.isPrivate, let page = controller.webView { shelf.effects.loaded(page) }
    }
    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {
        guard !profile.isPrivate, ["http","https"].contains(url.scheme) else { return }
        Task { try? await app.library?.recordVisit(url: url, title: title, typed: typed) }
    }
    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {
        guard !profile.isPrivate else { return }
        Task { try? await app.library?.updateTitle(url: url, title: title) }
    }
    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] { tabs.compactMap { adapters[$0.tab.id] } }
    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? { adapters[current.tab.id] }
}
