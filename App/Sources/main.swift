import StockShell

#if WISP_SPARKLE
import AppKit
import Sparkle

/// Only a configured distribution build links Sparkle. Keep the updater alive for the menu's weak target.
@MainActor
private enum ReleaseUpdates {
    static var controller: SPUStandardUpdaterController?

    static func start() {
        guard Bundle.main.url(forResource: "AfterSetup", withExtension: "zip") == nil,
              let menu = NSApp.mainMenu?.items.first?.submenu else { return }
        let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        controller = updater
        let item = NSMenuItem(title: "Check for Updates…",
                              action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
        item.target = updater
        menu.insertItem(item, at: min(1, menu.numberOfItems))
    }
}

WispApp.run(onLaunch: ReleaseUpdates.start)
#else
WispApp.run()
#endif
