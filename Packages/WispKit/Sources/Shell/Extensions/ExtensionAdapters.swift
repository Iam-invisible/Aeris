import AppKit
import BrowserCore
import WebKit

/// A Wisp tab as WebKit's extension APIs see it (`chrome.tabs`). WebKit compares tabs by identity, so the
/// bridge keeps one adapter per tab for as long as the tab is open. It only holds the tab's id and looks
/// everything up on demand, so it can't go stale when the tab sleeps or moves.
@MainActor
final class ExtensionTab: NSObject, WKWebExtensionTab {
    let id: UUID
    private(set) weak var model: BrowserWindowModel?
    private weak var bridge: ExtensionBridge?

    init(id: UUID, model: BrowserWindowModel, bridge: ExtensionBridge) {
        self.id = id
        self.model = model
        self.bridge = bridge
    }

    private var tab: BrowserTab? { model?.tab(id) }

    /// Only web views made with the extension controller. Tabs opened before the first extension was
    /// installed have none until they're re-created, and WebKit logs an error for each one it's handed.
    private var webView: WKWebView? {
        guard let webView = model?.liveWebView(for: id), webView.configuration.webExtensionController != nil else { return nil }
        return webView
    }

    func window(for context: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        model.flatMap { bridge?.windowAdapter(for: $0) }
    }

    func indexInWindow(for context: WKWebExtensionContext) -> Int {
        model?.allTabs.firstIndex { $0.id == id } ?? 0
    }

    func webView(for context: WKWebExtensionContext) -> WKWebView? { webView }
    func title(for context: WKWebExtensionContext) -> String? { tab?.displayTitle }
    func url(for context: WKWebExtensionContext) -> URL? { webView?.url ?? tab?.url }
    func isPinned(for context: WKWebExtensionContext) -> Bool { tab?.isPinned ?? false }
    func isLoadingComplete(for context: WKWebExtensionContext) -> Bool { !(tab?.isLoading ?? false) }
    func isSelected(for context: WKWebExtensionContext) -> Bool { model?.isVisible(id) ?? false }
    func size(for context: WKWebExtensionContext) -> CGSize { webView?.bounds.size ?? .zero }
    func zoomFactor(for context: WKWebExtensionContext) -> Double { Double(webView?.pageZoom ?? 1) }
    /// Clicking the extension's button or using its shortcut grants `activeTab` for this tab, like Chrome.
    func shouldGrantPermissionsOnUserGesture(for context: WKWebExtensionContext) -> Bool { true }

    func setZoomFactor(_ zoomFactor: Double, for context: WKWebExtensionContext,
                       completionHandler: @escaping ((any Error)?) -> Void) {
        model?.logExtension(context, url: tab?.url, action: "Zoom requested")
        webView?.pageZoom = CGFloat(zoomFactor)
        completionHandler(nil)
    }

    func setPinned(_ pinned: Bool, for context: WKWebExtensionContext,
                   completionHandler: @escaping ((any Error)?) -> Void) {
        if let model, let tab, tab.isPinned != pinned {
            model.select(id)
            model.togglePin(id)
        }
        completionHandler(nil)
    }

    func loadURL(_ url: URL, for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard let model, let tab else { return completionHandler(ExtensionBridge.error("The tab was closed.")) }
        model.logExtension(context, url: url, action: "Navigation requested")
        model.controller(for: tab).load(url)
        completionHandler(nil)
    }

    func reload(fromOrigin: Bool, for context: WKWebExtensionContext,
                completionHandler: @escaping ((any Error)?) -> Void) {
        model?.logExtension(context, url: tab?.url, action: "Reload requested")
        if fromOrigin { webView?.reloadFromOrigin() } else { webView?.reload() }
        completionHandler(nil)
    }

    func goBack(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        model?.logExtension(context, url: tab?.url, action: "Back requested")
        webView?.goBack()
        completionHandler(nil)
    }

    func goForward(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        model?.logExtension(context, url: tab?.url, action: "Forward requested")
        webView?.goForward()
        completionHandler(nil)
    }

    func activate(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        guard let model else { return completionHandler(ExtensionBridge.error("The tab was closed.")) }
        model.select(id)
        model.hostWindow?.makeKeyAndOrderFront(nil)
        completionHandler(nil)
    }

    func setSelected(_ selected: Bool, for context: WKWebExtensionContext,
                     completionHandler: @escaping ((any Error)?) -> Void) {
        // Wisp has no multi-select; selecting a tab shows it.
        if selected { model?.select(id) }
        completionHandler(nil)
    }

    func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        model?.close(id)
        completionHandler(nil)
    }

    func takeSnapshot(using configuration: WKSnapshotConfiguration, for context: WKWebExtensionContext,
                      completionHandler: @escaping (NSImage?, (any Error)?) -> Void) {
        guard let webView else { return completionHandler(nil, ExtensionBridge.error("The tab isn't loaded.")) }
        let url = webView.url
        guard let model, !model.isProtected(url), !model.isProtected(tab?.url) else {
            model?.logExtension(context, url: url, action: "Screenshot blocked")
            return completionHandler(nil, ExtensionBridge.error("Screenshots are off for protected sites."))
        }
        model.logExtension(context, url: url, action: "Screenshot requested")
        webView.takeSnapshot(with: configuration) { image, error in
            guard webView.url == url, !model.isProtected(url) else {
                return completionHandler(nil, ExtensionBridge.error("The page changed."))
            }
            completionHandler(image, error)
        }
    }
}

/// A Wisp window as extensions see it (`chrome.windows`). Its tabs are every Space's tabs, so a tab
/// changing in a Space you're not looking at is still a tab extensions know about.
@MainActor
final class ExtensionWindow: NSObject, WKWebExtensionWindow {
    private(set) weak var model: BrowserWindowModel?
    private weak var bridge: ExtensionBridge?

    init(model: BrowserWindowModel, bridge: ExtensionBridge) {
        self.model = model
        self.bridge = bridge
    }

    private var window: NSWindow? { model?.hostWindow }

    func tabs(for context: WKWebExtensionContext) -> [any WKWebExtensionTab] {
        guard let model, let bridge else { return [] }
        return model.allTabs.map { bridge.tabAdapter(for: $0.id, in: model) }
    }

    func activeTab(for context: WKWebExtensionContext) -> (any WKWebExtensionTab)? {
        guard let model, let bridge, let tab = model.selectedTab else { return nil }
        return bridge.tabAdapter(for: tab.id, in: model)
    }

    func windowType(for context: WKWebExtensionContext) -> WKWebExtension.WindowType { .normal }
    func isPrivate(for context: WKWebExtensionContext) -> Bool { model?.isPrivate ?? false }

    func windowState(for context: WKWebExtensionContext) -> WKWebExtension.WindowState {
        guard let window else { return .normal }
        if window.isMiniaturized { return .minimized }
        if window.styleMask.contains(.fullScreen) { return .fullscreen }
        if window.isZoomed { return .maximized }
        return .normal
    }

    func setWindowState(_ state: WKWebExtension.WindowState, for context: WKWebExtensionContext,
                        completionHandler: @escaping ((any Error)?) -> Void) {
        guard let window else { return completionHandler(nil) }
        switch state {
        case .minimized: window.miniaturize(nil)
        case .fullscreen: if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        case .maximized: if !window.isZoomed { window.zoom(nil) }
        default:
            if window.isMiniaturized { window.deminiaturize(nil) }
            if window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
        }
        completionHandler(nil)
    }

    func frame(for context: WKWebExtensionContext) -> CGRect { window?.frame ?? .null }
    func screenFrame(for context: WKWebExtensionContext) -> CGRect { window?.screen?.frame ?? NSScreen.main?.frame ?? .null }

    func setFrame(_ frame: CGRect, for context: WKWebExtensionContext,
                  completionHandler: @escaping ((any Error)?) -> Void) {
        if let window, let resolved = ExtensionWindowFrame.resolve(frame, current: window.frame) {
            window.setFrame(resolved, display: true, animate: false)
        }
        completionHandler(nil)
    }

    func focus(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        completionHandler(nil)
    }

    func close(for context: WKWebExtensionContext, completionHandler: @escaping ((any Error)?) -> Void) {
        window?.performClose(nil)
        completionHandler(nil)
    }
}
