import AppKit
import BrowserCore
import DesignSystem
import WebEngine
import WebKit

/// Builds the Wisp menus a page asks for (`PageMenuScript`): its right-click menu and its drop-down lists.
///
/// Why: so a page's menus look like the rest of Wisp. The right-click menu offers what WebKit's did for links,
/// images, selected text and the page, plus every feature's own items (Explain Simply, Highlight, Select Text in
/// Image), which features still add to an `NSMenu` exactly as they do for WebKit's menu.
@MainActor
enum PageMenuPresenter {
    private static let handler = PageMenuScript()

    /// Turns Wisp's page menus on for every web view (once, at launch).
    static func install() {
        guard PageMenuScript.present == nil else { return }
        PageMenuScript.present = { request, webView, reply in present(request, in: webView, reply: reply) }
        WebProfile.setFeatureMessageHandler(handler, named: PageMenuScript.handlerName, in: PageMenuScript.world)
        WebProfile.setFeatureScript(PageMenuScript.userScript(), named: PageMenuScript.scriptName)
    }

    private static func present(_ request: PageMenuRequest, in webView: WKWebView, reply: @escaping @MainActor (Int?) -> Void) {
        guard let window = webView.window else { reply(nil); return }
        let click = (webView as? WispWebView)?.lastClickInWindow ?? webView.convert(CGPoint(x: webView.bounds.midX, y: webView.bounds.midY), to: nil)
        switch request {
        case .select(let options, let selected, let rect):
            var point = click
            if let rect {
                let zoom = webView.pageZoom * webView.magnification
                let bottomLeft = CGPoint(x: rect.minX * zoom, y: rect.maxY * zoom + 4)
                point = webView.convert(webView.isFlipped ? bottomLeft
                                                          : CGPoint(x: bottomLeft.x, y: webView.bounds.height - bottomLeft.y),
                                        to: nil)
            }
            WispMenuCenter.show(selectItems(options, selected: selected, reply: reply), at: point, in: window) { picked in
                if !picked { reply(nil) }
            }
        case .context(let link, _, let image, let selection):
            let items = contextItems(link: link, image: image, selection: selection,
                                     webView: webView, click: click)
            WispMenuCenter.show(items, at: click, in: window)
        }
    }

    // MARK: Drop-downs

    private static func selectItems(_ options: [PageMenuRequest.Option], selected: Int,
                                    reply: @escaping @MainActor (Int?) -> Void) -> [WispMenuItem] {
        var items: [WispMenuItem] = []
        var group: String?
        for (index, option) in options.enumerated() {
            if option.group != group {
                group = option.group
                if let group { items.append(.header(group)) }
            }
            items.append(.action(option.label.isEmpty ? " " : option.label, isEnabled: option.isEnabled,
                                 isChecked: index == selected) { reply(index) })
        }
        return items
    }

    // MARK: Right-click

    private static func contextItems(link: URL?, image: URL?, selection: String?,
                                     webView: WKWebView, click: CGPoint) -> [WispMenuItem] {
        let model = (webView.window?.windowController as? BrowserWindowController)?.model
        let viewPoint = webView.convert(click, from: nil)
        let shareAnchor = (view: webView as NSView, rect: NSRect(origin: viewPoint, size: CGSize(width: 1, height: 1)))
        var items: [WispMenuItem] = []

        if let link {
            items += [
                .action("Open Link in New Tab", systemImage: "plus.square.on.square") { model?.open(link, inBackground: true) },
                .action("Open Link in Peek", systemImage: "rectangle.on.rectangle") { model?.openPeek(link) },
                .submenu("Open Link in Split View", systemImage: "rectangle.split.2x1", [
                    .action("Left", systemImage: "rectangle.lefthalf.filled") { model?.openSplitLink(link, beside: webView, left: true) },
                    .action("Right", systemImage: "rectangle.righthalf.filled") { model?.openSplitLink(link, beside: webView, left: false) }
                ]),
                .action("Copy Link", systemImage: "link") { copy(link.absoluteString) },
                .action("Download Linked File", systemImage: "arrow.down.circle") { model?.startDownload(link) },
                .action("Schedule Download…", systemImage: "clock", isEnabled: model?.canUseBoards == true && CanvasCard.accepts(link)) {
                    model?.everydaySheet = .downloads(link)
                },
                .submenu("Share Link", systemImage: "square.and.arrow.up",
                         WispShare.items(for: [link], moreFrom: shareAnchor)),
                .separator,
            ]
        }

        // Features add their items to an NSMenu, telling what was clicked by WebKit's item identifiers; give them
        // placeholders where Wisp's own groups go, then swap the groups in.
        let menu = NSMenu()
        func placeholder(_ id: String) {
            let item = NSMenuItem(title: id, action: nil, keyEquivalent: "")
            item.identifier = NSUserInterfaceItemIdentifier(id)
            menu.addItem(item)
        }
        if image != nil {
            placeholder("WKMenuItemIdentifierOpenImageInNewWindow")
            placeholder("WKMenuItemIdentifierDownloadImage")
            placeholder("WKMenuItemIdentifierCopyImage")
        }
        if selection != nil {
            placeholder("WKMenuItemIdentifierLookUp")
            placeholder("WKMenuItemIdentifierSearchWeb")
            placeholder("WKMenuItemIdentifierCopy")
        }
        (webView as? WispWebView)?.addFeatureItems(to: menu, at: viewPoint)

        var placedImage = false, placedSelection = false
        for item in menu.items {
            let id = item.identifier?.rawValue ?? ""
            if id.hasPrefix("WKMenuItemIdentifier") {
                if let image, id.contains("Image"), !placedImage {
                    placedImage = true
                    items += imageItems(image, model: model, shareAnchor: shareAnchor) + [.separator]
                } else if let selection, !id.contains("Image"), !placedSelection {
                    placedSelection = true
                    items += selectionItems(selection, webView: webView, viewPoint: viewPoint, model: model,
                                            shareAnchor: shareAnchor)
                }
            } else {
                items.append(convert(item))
            }
        }

        if link == nil, image == nil, selection == nil {
            items += [
                .separator,
                .action("Back", systemImage: "chevron.left", isEnabled: webView.canGoBack) { webView.goBack() },
                .action("Forward", systemImage: "chevron.right", isEnabled: webView.canGoForward) { webView.goForward() },
                .action("Reload", systemImage: "arrow.clockwise") { webView.reload() },
                .separator,
                .submenu("Share Page", systemImage: "square.and.arrow.up",
                         webView.url.map { WispShare.items(for: [$0], moreFrom: shareAnchor) } ?? []),
                .action("Print…", systemImage: "printer") { model?.printPage() },
            ]
        }
        if webView.isInspectable {
            items += [.separator, .action("Inspect Element", systemImage: "hammer") { webView.showWebInspector() }]
        }
        return PageMenuOptions.visible(items, hidden: model?.settings.settings.hiddenPageActions ?? [])
    }

    private static func imageItems(_ image: URL, model: BrowserWindowModel?,
                                   shareAnchor: (view: NSView, rect: NSRect)) -> [WispMenuItem] {
        [
            .action("Open Image in New Tab", systemImage: "photo") { model?.open(image, inBackground: true) },
            .action("Save Image", systemImage: "arrow.down.circle") { model?.startDownload(image) },
            .action("Copy Image", systemImage: "doc.on.doc") { copyImage(image, through: model?.profile.proxiedSession) },
            .action("Copy Image Address", systemImage: "link") { copy(image.absoluteString) },
            .submenu("Share Image", systemImage: "square.and.arrow.up", WispShare.items(for: [image], moreFrom: shareAnchor)),
        ]
    }

    private static func selectionItems(_ text: String, webView: WKWebView, viewPoint: CGPoint,
                                       model: BrowserWindowModel?,
                                       shareAnchor: (view: NSView, rect: NSRect)) -> [WispMenuItem] {
        let short = text.count > 24 ? String(text.prefix(22)).trimmingCharacters(in: .whitespaces) + "…" : text
        let engine = model?.settings.settings.searchEngine ?? .google
        return [
            .action("Copy", systemImage: "doc.on.doc") { NSApp.sendAction(#selector(NSText.copy(_:)), to: webView, from: nil) },
            .action("Look Up “\(short)”", systemImage: "character.book.closed") {
                webView.showDefinition(for: NSAttributedString(string: text), at: viewPoint)
            },
            .action("Search \(engine.displayName) for “\(short)”", systemImage: "magnifyingglass") {
                model?.open(engine.searchURL(for: text))
            },
            .submenu("Share", systemImage: "square.and.arrow.up", WispShare.items(for: [text], moreFrom: shareAnchor)),
        ]
    }

    /// A feature's `NSMenuItem` as a Wisp row. Its target is Wisp's own object, so its action can run after the
    /// menu has closed.
    private static func convert(_ item: NSMenuItem) -> WispMenuItem {
        if item.isSeparatorItem { return .separator }
        if let submenu = item.submenu {
            return .submenu(item.title, submenu.items.map(convert))
        }
        var row = WispMenuItem.action(item.title, isEnabled: item.isEnabled, isChecked: item.state == .on) {
            guard let action = item.action else { return }
            NSApp.sendAction(action, to: item.target, from: item)
        }
        row.image = item.image
        return row
    }

    private static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }

    /// `proxied`: the Space's proxy session, so the image server sees the proxy's address like the page did.
    private static func copyImage(_ url: URL, through proxied: URLSession?) {
        Task {
            guard let (data, _) = try? await (proxied ?? .shared).data(from: url), let image = NSImage(data: data) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
        }
    }
}
