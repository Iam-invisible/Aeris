import AppKit
import WebKit

/// Wisp's web view: a `WKWebView` that lets features add items to the page's right-click menu (Explain Simply
/// on selected text), whether that's WebKit's menu (text fields, videos, ⌥-click) or Wisp's own (`PageMenuScript`). Subclassing and overriding `willOpenMenu(_:with:)` is public AppKit API; nothing private is
/// touched, and with no feature asking, the menu is WebKit's own.
public final class WispWebView: WKWebView {
    /// Called as the page's context menu opens, to add items. Set by the app; nil adds nothing.
    @MainActor public static var extendContextMenu: ((WKWebView, NSMenu) -> Void)?
    /// More features' menu additions (highlights, text in images), called after `extendContextMenu`.
    @MainActor private static var menuExtenders: [(WKWebView, NSMenu) -> Void] = []
    /// Where the last context menu was opened, in this view's coordinates.
    public private(set) var lastMenuLocation: CGPoint?

    /// Adds a feature's context-menu additions for every page from now on (call once).
    @MainActor public static func addContextMenuExtender(_ extend: @escaping (WKWebView, NSMenu) -> Void) {
        menuExtenders.append(extend)
    }

    /// Why a feature's floating window over a page (the autofill menu, the save-password prompt) should go.
    public enum PageLeave {
        /// The page stopped taking typing: another tab, Space or Wisp page took over, or it left its window.
        case lostFocus(WKWebView)
        /// The whole window was covered (the Touch ID lock, the panic button): nothing may float over it.
        case windowCovered(NSWindow)
    }

    /// Features that float windows over pages, told when those should go. Floating windows are child windows of
    /// the browser window, so a SwiftUI cover inside it can't hide them.
    @MainActor private static var pageLeaveHandlers: [(PageLeave) -> Void] = []

    /// Tells `handler` whenever a page stops taking typing or a window is covered (call once per feature).
    @MainActor public static func addPageLeaveHandler(_ handler: @escaping (PageLeave) -> Void) {
        pageLeaveHandlers.append(handler)
    }

    /// Called by Shell as it covers `window` (lock, panic).
    @MainActor public static func windowCovered(_ window: NSWindow) {
        for handler in pageLeaveHandlers { handler(.windowCovered(window)) }
    }

    public override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { for handler in Self.pageLeaveHandlers { handler(.lostFocus(self)) } }
        return resigned
    }

    public override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { for handler in Self.pageLeaveHandlers { handler(.lostFocus(self)) } }
        super.viewWillMove(toWindow: newWindow)
    }

    /// Where the last click (left or right) landed, in window coordinates. A page's menu opens there.
    public private(set) var lastClickInWindow: CGPoint?

    public override func mouseDown(with event: NSEvent) {
        lastClickInWindow = event.locationInWindow
        super.mouseDown(with: event)
    }

    public override func rightMouseDown(with event: NSEvent) {
        lastClickInWindow = event.locationInWindow
        super.rightMouseDown(with: event)
    }

    /// Runs the features' menu additions on a menu Wisp builds itself (its own page menu), as if it had opened
    /// at `point` (this view's coordinates). Callers put placeholder items with WebKit's identifiers in `menu`
    /// so features can tell what was clicked (`WebContextMenu`).
    public func addFeatureItems(to menu: NSMenu, at point: CGPoint) {
        lastMenuLocation = point
        Self.extendContextMenu?(self, menu)
        for extend in Self.menuExtenders { extend(self, menu) }
    }

    public override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        super.willOpenMenu(menu, with: event)
        lastMenuLocation = convert(event.locationInWindow, from: nil)
        Self.extendContextMenu?(self, menu)
        for extend in Self.menuExtenders { extend(self, menu) }
    }
}

/// What WebKit put in a context menu, read from its items' identifiers. WebKit names them
/// ("WKMenuItemIdentifierCopy"); an identifier that changes in a future WebKit just means Wisp's extra item
/// doesn't appear.
public enum WebContextMenu {
    static let selectionIdentifiers: Set<String> = ["WKMenuItemIdentifierCopy", "WKMenuItemIdentifierLookUp",
                                                    "WKMenuItemIdentifierSearchWeb", "WKMenuItemIdentifierTranslate"]

    /// Whether the menu is for selected text (it offers Copy, Look Up or Search with…).
    @MainActor
    public static func isForSelectedText(_ menu: NSMenu) -> Bool {
        menu.items.contains { selectionIdentifiers.contains($0.identifier?.rawValue ?? "") }
    }

    static let imageIdentifiers: Set<String> = ["WKMenuItemIdentifierCopyImage", "WKMenuItemIdentifierDownloadImage",
                                                "WKMenuItemIdentifierOpenImageInNewWindow"]

    /// Whether the menu is for an image (it offers Copy Image or Download Image).
    @MainActor
    public static func isForImage(_ menu: NSMenu) -> Bool {
        menu.items.contains { imageIdentifiers.contains($0.identifier?.rawValue ?? "") }
    }

    /// Whether the menu is for a video or audio element (WebKit's media items: full screen, controls, mute…).
    @MainActor
    public static func isForMedia(_ menu: NSMenu) -> Bool {
        menu.items.contains { item in
            let id = item.identifier?.rawValue ?? ""
            return id.contains("Media") || id.contains("Video") || id.contains("FullScreen") || id.contains("PlayPause")
        }
    }

    /// Where an item about the selection fits: right after Look Up / Translate / Search, or at the top.
    @MainActor
    public static func selectionInsertionIndex(in menu: NSMenu) -> Int {
        let last = menu.items.lastIndex { selectionIdentifiers.subtracting(["WKMenuItemIdentifierCopy"]).contains($0.identifier?.rawValue ?? "") }
        return last.map { $0 + 1 } ?? 0
    }
}
