import AppKit
import LiveText
import PageMemory
import WebEngine
import WebKit

/// The everyday helpers' page menu items: Highlight (on selected text), Remove Highlight (on a highlight) and
/// Select Text in Image (on a picture or video). Each shows only while its switch is on.
@MainActor
final class ConvenienceMenu: NSObject {
    static let shared = ConvenienceMenu()

    /// The highlight under the last right-click, if any (the page says so just before the menu opens).
    var clickedHighlight: (ObjectIdentifier, UUID)?

    func extend(_ menu: NSMenu, for webView: WKWebView) {
        guard let controller = webView.window?.windowController as? BrowserWindowController else { return }
        let model = controller.model
        let helpers = model.helpers
        let isPeek = model.peekWebView === webView
        if !isPeek, helpers.highlights, model.isEnabled(.notes), !model.isPrivate {
            if WebContextMenu.isForSelectedText(menu) {
                let item = makeItem("Highlight", symbol: "highlighter", action: #selector(highlight(_:)), webView: webView)
                menu.insertItem(item, at: WebContextMenu.selectionInsertionIndex(in: menu))
            }
            if let (owner, id) = clickedHighlight, owner == ObjectIdentifier(webView) {
                let item = makeItem("Remove Highlight", symbol: "eraser", action: #selector(removeHighlight(_:)), webView: webView)
                item.representedObject = Target(webView: webView, id: id)
                menu.insertItem(item, at: 0)
                menu.insertItem(.separator(), at: 1)
            }
        }
        if helpers.liveText, LiveTextOverlay.isSupported,
           WebContextMenu.isForImage(menu) || WebContextMenu.isForMedia(menu),
           let point = (webView as? WispWebView)?.lastMenuLocation {
            let item = makeItem("Select Text in Image", symbol: "text.viewfinder", action: #selector(wispSelectTextInImage(_:)), webView: webView)
            item.representedObject = Target(webView: webView, point: point)
            menu.addItem(.separator())
            menu.addItem(item)
        }
        clickedHighlight = nil
    }

    private func makeItem(_ title: String, symbol: String, action: Selector, webView: WKWebView) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = Target(webView: webView)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }

    private func model(for webView: WKWebView) -> BrowserWindowModel? {
        (webView.window?.windowController as? BrowserWindowController)?.model
    }

    @objc private func highlight(_ sender: NSMenuItem) {
        guard let webView = (sender.representedObject as? Target)?.webView else { return }
        model(for: webView)?.highlightSelection(in: webView)
    }

    @objc private func removeHighlight(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? Target, let webView = target.webView, let id = target.id else { return }
        model(for: webView)?.removeHighlight(id, in: webView)
    }

    // Not `selectText(_:)`: that's AppKit's own action name.
    @objc private func wispSelectTextInImage(_ sender: NSMenuItem) {
        guard let target = sender.representedObject as? Target, let webView = target.webView, let point = target.point else { return }
        model(for: webView)?.selectTextInImage(at: point, in: webView)
    }

    /// The menu item keeps the web view weakly: a menu can outlive its page.
    private final class Target {
        weak var webView: WKWebView?
        let id: UUID?
        let point: CGPoint?
        init(webView: WKWebView, id: UUID? = nil, point: CGPoint? = nil) {
            self.webView = webView
            self.id = id
            self.point = point
        }
    }
}
