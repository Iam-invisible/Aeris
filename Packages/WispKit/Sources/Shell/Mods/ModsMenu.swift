import AppKit
import BrowserCore

/// The menu bar's Mods menu: Browse Mods… (the store), then the mods you've installed under their kind, checked while
/// they're on, then a way to turn them all off and the settings. Rebuilt each time it opens, since installing happens
/// in the store. Items go to `AppController`, which also ticks them in `validateMenuItem`.
///
/// Why only installed mods: like apps, you pick what you want from the store, and the menu stays short, holding
/// just your own.
@MainActor
final class ModsMenu: NSObject, NSMenuDelegate {
    static let shared = ModsMenu()
    /// Set by AppController at launch.
    var settings: SettingsStore?

    func build() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        fill(menu)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        fill(menu)
    }

    private func fill(_ menu: NSMenu) {
        menu.addItem(NSMenuItem(title: "Browse Mods…", action: #selector(AppController.showModsStore(_:)), keyEquivalent: ""))
        let installed = settings?.settings.mods.installedMods ?? []
        if installed.isEmpty {
            menu.addItem(.separator())
            let empty = NSMenuItem(title: "No Mods Installed", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for kind in ModKind.looks {
            let mods = installed.filter { $0.kind == kind }
            guard !mods.isEmpty else { continue }
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: kind.displayName))
            for mod in mods {
                let item = NSMenuItem(title: mod.title, action: #selector(AppController.toggleMod(_:)), keyEquivalent: "")
                item.representedObject = mod.id
                item.toolTip = mod.summary
                menu.addItem(item)
            }
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Turn Off All Mods", action: #selector(AppController.turnOffAllMods(_:)),
                                keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Mods Settings…", action: #selector(AppController.showModsSettings(_:)),
                                keyEquivalent: ""))
    }
}
