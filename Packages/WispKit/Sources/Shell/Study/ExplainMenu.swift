import AppKit
import BrowserCore
import WebEngine
import WebKit

/// "Explain Simply" in the page's right-click menu, on selected text, while Explain simply is on and the
/// assistant may use it.
@MainActor
final class ExplainMenu: NSObject {
    static let shared = ExplainMenu()

    /// Adds the item to every page's menu from now on (once, at launch).
    static func install() {
        guard WispWebView.extendContextMenu == nil else { return }
        WispWebView.extendContextMenu = { webView, menu in shared.extend(menu, for: webView) }
    }

    private func extend(_ menu: NSMenu, for webView: WKWebView) {
        guard let controller = webView.window?.windowController as? BrowserWindowController else { return }
        let selection = WebContextMenu.isForSelectedText(menu)
        if controller.model.asksQuestions, selection || !WebContextMenu.isForMedia(menu) {
            let item = NSMenuItem(title: selection ? "Ask about selection…" : "Ask about graph or equation…",
                                  action: #selector(ask(_:)), keyEquivalent: "")
            item.target = self
            let target = WeakWebView(webView)
            if !selection { target.point = (webView as? WispWebView)?.lastMenuLocation }
            item.representedObject = target
            item.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
            menu.insertItem(item, at: WebContextMenu.selectionInsertionIndex(in: menu))
        }
        if selection, controller.model.canUseBoards {
            let graph = NSMenuItem(title: "Graph or calculate…", action: #selector(graph(_:)), keyEquivalent: "")
            graph.representedObject = WeakWebView(webView)
            graph.target = self
            graph.image = NSImage(systemSymbolName: "function", accessibilityDescription: nil)
            menu.insertItem(graph, at: WebContextMenu.selectionInsertionIndex(in: menu))
        }
        guard selection, controller.model.canExplain else { return }
        let item = NSMenuItem(title: "Explain Simply", action: #selector(explain(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = WeakWebView(webView)
        item.image = NSImage(systemSymbolName: "text.bubble", accessibilityDescription: nil)
        menu.insertItem(item, at: WebContextMenu.selectionInsertionIndex(in: menu))
    }

    @objc private func graph(_ sender: NSMenuItem) {
        guard let web = (sender.representedObject as? WeakWebView)?.webView,
              let controller = web.window?.windowController as? BrowserWindowController else { return }
        controller.model.graphSelection(web)
    }

    @objc private func ask(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? WeakWebView, let web = target.webView,
              let controller = web.window?.windowController as? BrowserWindowController else { return }
        controller.model.prepareQuestion(in: web, figureAt: target.point)
    }

    @objc private func explain(_ sender: NSMenuItem) {
        guard let webView = (sender.representedObject as? WeakWebView)?.webView,
              let controller = webView.window?.windowController as? BrowserWindowController else { return }
        controller.model.explainSelection(in: webView)
    }

    /// The menu item keeps the web view weakly: a menu can outlive its page.
    private final class WeakWebView {
        weak var webView: WKWebView?
        var point: CGPoint?
        init(_ webView: WKWebView) { self.webView = webView }
    }
}
