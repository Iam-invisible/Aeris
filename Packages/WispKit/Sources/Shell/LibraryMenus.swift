import AppKit
import BrowserCore
import WebEngine

/// Fills the dynamic parts of the History and Bookmarks menus each time they open.
@MainActor
final class LibraryMenus: NSObject, NSMenuDelegate {
    private let library: Library
    private let open: (URL) -> Void
    /// Items tagged with this are rebuilt on every open; everything else is static.
    private static let dynamicTag = 9_001

    init(library: Library, open: @escaping (URL) -> Void) {
        self.library = library
        self.open = open
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items where item.tag == Self.dynamicTag { menu.removeItem(item) }
        switch menu.title {
        case "History":
            let pages = library.recentPages
            guard !pages.isEmpty else { return }
            menu.addItem(dynamic(.separator()))
            menu.addItem(dynamic(header("Recently Visited")))
            for page in pages { menu.addItem(item(page.displayTitle, url: page.url)) }
        case "Bookmarks":
            let favorites = library.favorites
            let others = library.regularBookmarks
            if !favorites.isEmpty {
                menu.addItem(dynamic(.separator()))
                menu.addItem(dynamic(header("Favorites")))
                for bookmark in favorites { menu.addItem(item(bookmark.displayTitle, url: bookmark.url)) }
            }
            if !others.isEmpty {
                menu.addItem(dynamic(.separator()))
                menu.addItem(dynamic(header("Bookmarks")))
                addTree(of: others, to: menu)
            }
        default:
            break
        }
    }

    /// Bookmarks in folders (from an import) go in submenus, in the order they were saved.
    private func addTree(of bookmarks: [Bookmark], to menu: NSMenu) {
        var folders: [[String]: NSMenu] = [:]
        func submenu(for path: [String]) -> NSMenu {
            guard let name = path.last else { return menu }
            if let existing = folders[path] { return existing }
            let parent = submenu(for: Array(path.dropLast()))
            let child = NSMenu(title: name)
            let folderItem = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            folderItem.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            folderItem.submenu = child
            folderItem.tag = Self.dynamicTag
            parent.addItem(folderItem)
            folders[path] = child
            return child
        }
        for bookmark in bookmarks {
            submenu(for: bookmark.folder).addItem(item(bookmark.displayTitle, url: bookmark.url))
        }
    }

    private func dynamic(_ item: NSMenuItem) -> NSMenuItem {
        item.tag = Self.dynamicTag
        return item
    }

    private func header(_ title: String) -> NSMenuItem {
        if #available(macOS 14.0, *) {
            return NSMenuItem.sectionHeader(title: title)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func item(_ title: String, url: URL) -> NSMenuItem {
        let shortTitle = title.count > 60 ? String(title.prefix(57)) + "…" : title
        let item = NSMenuItem(title: shortTitle, action: #selector(openItem(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = url
        item.toolTip = url.absoluteString
        if let favicon = FaviconLoader.shared.cached(host: url.host()) {
            let image = NSImage(cgImage: favicon, size: NSSize(width: 16, height: 16))
            item.image = image
        } else {
            item.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        }
        item.tag = Self.dynamicTag
        return item
    }

    @objc private func openItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        open(url)
    }
}
