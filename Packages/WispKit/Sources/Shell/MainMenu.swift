import AppKit
import BrowserCore

/// The menu bar. Items have no target, so they travel the responder chain: the key
/// `BrowserWindowController` handles window actions, and `AppController` handles app-wide ones.
/// Commands built with `bound` take their keys from the shortcut preset and the user's changes
/// (`applyShortcuts`); the rest keep fixed keys.
@MainActor
enum MainMenu {
    static func build(menuDelegate: NSMenuDelegate) -> NSMenu {
        let main = NSMenu()
        main.addItem(submenu(Brand.name, appMenu()))
        main.addItem(submenu("File", fileMenu()))
        main.addItem(submenu("Edit", editMenu()))
        main.addItem(submenu("View", viewMenu()))
        let history = historyMenu()
        history.delegate = menuDelegate
        main.addItem(submenu("History", history))
        let bookmarks = bookmarksMenu()
        bookmarks.delegate = menuDelegate
        main.addItem(submenu("Bookmarks", bookmarks))
        main.addItem(submenu("Spaces", spacesMenu()))
        main.addItem(featureSubmenu("Mods", ModsMenu.shared.build(), .mods))
        let window = windowMenu()
        main.addItem(submenu("Window", window))
        NSApp.windowsMenu = window
        let help = NSMenu(title: "Help")
        main.addItem(submenu("Help", help))
        NSApp.helpMenu = help
        return main
    }

    private static func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        menu.title = title
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private static func item(_ title: String, _ action: Selector?, _ key: String = "",
                             _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.tag = tag
        return item
    }

    /// A command whose shortcut follows Settings ▸ Shortcuts. Its keys are set by `applyShortcuts`.
    private static func bound(_ title: String, _ action: Selector?, _ command: ShortcutAction) -> NSMenuItem {
        let item = item(title, action)
        boundItems[command] = item
        return item
    }

    private static var boundItems: [ShortcutAction: NSMenuItem] = [:]

    /// Puts the preset's keys, with the user's changes, on every command in the menu bar.
    static func applyShortcuts(_ map: ShortcutMap) {
        for (command, item) in boundItems {
            let shortcut = map.shortcut(for: command)
            item.keyEquivalent = shortcut?.keyEquivalent ?? ""
            item.keyEquivalentModifierMask = shortcut?.modifierFlags ?? []
        }
    }

    private static func appMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("About \(Brand.name)", #selector(AppController.showAbout(_:)), .showAbout))
        menu.addItem(.separator())
        menu.addItem(bound("Settings…", #selector(AppController.showSettings(_:)), .showSettings))
        menu.addItem(featureItem(bound("Passwords…", #selector(AppController.showPasswords(_:)), .passwords), .passwords))
        menu.addItem(.separator())
        let services = NSMenu()
        menu.addItem(submenu("Services", services))
        NSApp.servicesMenu = services
        menu.addItem(.separator())
        menu.addItem(item("Hide \(Brand.name)", #selector(NSApplication.hide(_:)), "h"))
        menu.addItem(item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]))
        menu.addItem(item("Show All", #selector(NSApplication.unhideAllApplications(_:))))
        menu.addItem(.separator())
        menu.addItem(item("Quit \(Brand.name)", #selector(NSApplication.terminate(_:)), "q"))
        return menu
    }

    /// A submenu that belongs to one feature. Submenu titles aren't validated like items, so
    /// `applyFeatures(_:to:)` hides them when the feature is turned off.
    private static func featureSubmenu(_ title: String, _ menu: NSMenu, _ feature: BrowserFeature) -> NSMenuItem {
        let item = submenu(title, menu)
        item.identifier = NSUserInterfaceItemIdentifier(featurePrefix + feature.rawValue)
        return item
    }

    /// Marks a menu item as one feature's, so `applyFeatures(_:to:)` hides it while that feature is off, even
    /// when no browser window is in front to validate it (Settings, say).
    private static func featureItem(_ item: NSMenuItem, _ feature: BrowserFeature) -> NSMenuItem {
        item.identifier = NSUserInterfaceItemIdentifier(featurePrefix + feature.rawValue)
        return item
    }

    private static let featurePrefix = "wisp.feature."

    /// Shows or hides the feature menus and items (Take Screenshot, Show Reader…) to match Settings.
    static func applyFeatures(_ settings: BrowserSettings, to menu: NSMenu?) {
        for item in menu?.items ?? [] {
            if let id = item.identifier?.rawValue, id.hasPrefix(featurePrefix),
               let feature = BrowserFeature(rawValue: String(id.dropFirst(featurePrefix.count))) {
                item.isHidden = !settings.isEnabled(feature)
            }
            if let submenu = item.submenu { applyFeatures(settings, to: submenu) }
        }
    }

    private static func fileMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("New Tab", #selector(AppController.newTab(_:)), .newTab))
        menu.addItem(bound("New Window", #selector(AppController.newWindow(_:)), .newWindow))
        menu.addItem(bound("New Temporary Identity", #selector(AppController.newTemporaryIdentity(_:)), .newTemporaryIdentity))
        menu.addItem(bound("New Private Window", #selector(AppController.newPrivateWindow(_:)), .newPrivateWindow))
        menu.addItem(bound("New Tab Folder", #selector(BrowserWindowController.newTabFolder(_:)), .newTabFolder))
        menu.addItem(.separator())
        menu.addItem(bound("Open Location…", #selector(BrowserWindowController.openLocation(_:)), .openLocation))
        menu.addItem(bound("Reopen Closed Tab", #selector(BrowserWindowController.reopenClosedTab(_:)), .reopenClosedTab))
        menu.addItem(bound("Reopen Closed Window", #selector(AppController.restoreWindow(_:)), .restoreWindow))
        menu.addItem(bound("Schedule Downloads…", #selector(BrowserWindowController.scheduleFile(_:)), .scheduleFile))
        menu.addItem(bound("Open in \(Brand.name) Window", #selector(MiniWindowController.openInWisp(_:)), .openInWispWindow))
        menu.addItem(.separator())
        menu.addItem(bound("Close Tab", #selector(BrowserWindowController.closeTab(_:)), .closeTab))
        menu.addItem(bound("Close Window", #selector(NSWindow.performClose(_:)), .closeWindow))
        menu.addItem(.separator())
        menu.addItem(featureItem(bound("Make Web App…", #selector(BrowserWindowController.makeWebApp(_:)), .makeWebApp), .webApps))
        menu.addItem(.separator())
        menu.addItem(bound("Print…", #selector(BrowserWindowController.printPage(_:)), .print))
        let screenshots = NSMenu()
        screenshots.addItem(bound("Area…", #selector(BrowserWindowController.screenshotArea(_:)), .screenshotArea))
        screenshots.addItem(bound("Visible Area", #selector(BrowserWindowController.screenshotVisibleArea(_:)), .screenshotVisibleArea))
        screenshots.addItem(bound("Full Page", #selector(BrowserWindowController.screenshotFullPage(_:)), .screenshotFullPage))
        menu.addItem(featureSubmenu("Take Screenshot", screenshots, .screenshots))
        return menu
    }

    private static func editMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("Undo", Selector(("undo:")), "z"))
        menu.addItem(item("Redo", Selector(("redo:")), "z", [.command, .shift]))
        menu.addItem(.separator())
        menu.addItem(item("Cut", #selector(NSText.cut(_:)), "x"))
        menu.addItem(item("Copy", #selector(NSText.copy(_:)), "c"))
        menu.addItem(item("Paste", #selector(NSText.paste(_:)), "v"))
        menu.addItem(item("Paste and Match Style", #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift]))
        menu.addItem(item("Select All", #selector(NSText.selectAll(_:)), "a"))
        menu.addItem(.separator())
        menu.addItem(bound("Copy Tabs as List", #selector(BrowserWindowController.copySelectedList(_:)), .copySelectedList))
        menu.addItem(bound("Copy Tabs as Markdown", #selector(BrowserWindowController.copySelectedMarkdown(_:)), .copySelectedMarkdown))
        menu.addItem(bound("Copy Link", #selector(BrowserWindowController.copyPageLink(_:)), .copyLink))
        menu.addItem(featureItem(bound("Add Selection to Note", #selector(BrowserWindowController.addSelectionToNote(_:)), .addSelectionToNote), .notes))
        menu.addItem(.separator())
        menu.addItem(bound("Find…", #selector(BrowserWindowController.showFind(_:)), .find))
        menu.addItem(bound("Find Next", #selector(BrowserWindowController.findNext(_:)), .findNext))
        menu.addItem(bound("Find Previous", #selector(BrowserWindowController.findPrevious(_:)), .findPrevious))
        menu.addItem(.separator())
        menu.addItem(item("Emoji & Symbols", #selector(NSApplication.orderFrontCharacterPalette(_:)), " ", [.command, .control]))
        return menu
    }

    private static func viewMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("Toggle Sidebar", #selector(BrowserWindowController.toggleWispSidebar(_:)), .toggleSidebar))
        let layouts = NSMenu()
        for (index, layout) in TabLayout.allCases.enumerated() {
            let commands: [ShortcutAction] = [.layout1, .layout2, .layout3, .layout4]
            let entry = bound(layout.displayName, #selector(AppController.setTabLayout(_:)), commands[index])
            entry.tag = index
            layouts.addItem(entry)
        }
        menu.addItem(submenu("Tab Layout", layouts))
        menu.addItem(bound("Lightweight Mode", #selector(AppController.toggleLightweightMode(_:)), .lightweightMode))
        menu.addItem(.separator())
        menu.addItem(bound("Tools Menu", #selector(BrowserWindowController.toggleToolsMenu(_:)), .quickMenu))
        menu.addItem(bound("Zen Mode", #selector(BrowserWindowController.toggleZenMode(_:)), .toggleZenMode))
        menu.addItem(bound("Calculator…", #selector(BrowserWindowController.showCalculator(_:)), .showCalculator))
        menu.addItem(bound("Customize Right-Click Menu…", #selector(BrowserWindowController.showRightClickOptions(_:)), .showRightClickOptions))
        menu.addItem(bound("Start Page", #selector(BrowserWindowController.showStartPage(_:)), .showStartPage))
        menu.addItem(bound("Privacy Center", #selector(BrowserWindowController.openPrivacyCenter(_:)), .openPrivacyCenter))
        menu.addItem(bound("Student Desk", #selector(BrowserWindowController.openStudentDesk(_:)), .openStudentDesk))
        menu.addItem(bound("Canvas", #selector(BrowserWindowController.openCanvas(_:)), .openCanvas))
        menu.addItem(bound("Add Page to Canvas", #selector(BrowserWindowController.sendToCanvas(_:)), .sendToCanvas))
        menu.addItem(bound("Live Tabs", #selector(BrowserWindowController.openLiveTabs(_:)), .openLiveTabs))
        menu.addItem(bound("Pin Live Tab…", #selector(BrowserWindowController.pinLiveTab(_:)), .pinLiveTab))
        menu.addItem(bound("Show All Tabs", #selector(BrowserWindowController.showTabOverview(_:)), .showAllTabs))
        menu.addItem(bound("Swap Split Panes", #selector(BrowserWindowController.swapSplitPanes(_:)), .swapSplitPanes))
        menu.addItem(bound("Exit Split View", #selector(BrowserWindowController.exitSplitView(_:)), .exitSplitView))
        menu.addItem(.separator())
        menu.addItem(bound("Reload Page", #selector(BrowserWindowController.reloadPage(_:)), .reload))
        menu.addItem(bound("Reload Ignoring Cache", #selector(BrowserWindowController.reloadIgnoringCache(_:)), .reloadIgnoringCache))
        menu.addItem(bound("Stop", #selector(BrowserWindowController.stopLoadingPage(_:)), .stop))
        menu.addItem(.separator())
        // Page tools. Each one is hidden while its feature is off (`applyFeatures`).
        menu.addItem(featureItem(bound("Show Reader", #selector(BrowserWindowController.toggleReader(_:)), .reader), .reader))
        menu.addItem(featureItem(bound("Translate Page", #selector(BrowserWindowController.toggleTranslation(_:)), .translate), .translate))
        let dark = NSMenu()
        for (index, mode) in DarkPagesMode.allCases.enumerated() {
            let commands: [ShortcutAction] = [.darkMode1, .darkMode2, .darkMode3]
            let entry = bound(mode.displayName, #selector(BrowserWindowController.setDarkPagesMode(_:)), commands[index])
            entry.tag = index
            dark.addItem(entry)
        }
        dark.addItem(.separator())
        dark.addItem(bound("Turn Off on This Site", #selector(BrowserWindowController.toggleDarkModeForSite(_:)), .toggleDarkModeForSite))
        menu.addItem(featureSubmenu("Dark Mode for Websites", dark, .darkMode))
        menu.addItem(featureItem(bound("Mute Tab", #selector(BrowserWindowController.toggleMuteTab(_:)), .muteTab), .media))
        menu.addItem(featureItem(bound("Sound Mixer…", #selector(BrowserWindowController.showSoundMixer(_:)), .showSoundMixer), .media))
        menu.addItem(featureItem(bound("Picture in Picture", #selector(BrowserWindowController.togglePictureInPicture(_:)), .pictureInPicture), .media))
        menu.addItem(.separator())
        // Power tools, also hidden while their feature is off.
        menu.addItem(featureItem(bound("Focus", #selector(BrowserWindowController.toggleFocus(_:)), .focus), .focus))
        menu.addItem(featureItem(bound("Show Notes", #selector(BrowserWindowController.toggleNotes(_:)), .notes), .notes))
        menu.addItem(featureItem(bound("Discreet Notes", #selector(BrowserWindowController.toggleDiscreetNotes(_:)), .toggleDiscreetNotes), .notes))
        menu.addItem(featureItem(bound("Hide Side Apps Bar", #selector(BrowserWindowController.toggleSideAppsBar(_:)), .toggleSideAppsBar), .sideApps))
        menu.addItem(featureItem(bound("Add Page to Side Apps", #selector(BrowserWindowController.addPageToSideApps(_:)), .addPageToSideApps), .sideApps))
        menu.addItem(featureItem(bound("Boost This Site…", #selector(BrowserWindowController.toggleBoost(_:)), .boost), .boosts))
        menu.addItem(featureItem(bound("Watch Part of Page…", #selector(BrowserWindowController.watchPartOfPage(_:)), .watchPartOfPage), .pageWatch))
        menu.addItem(featureItem(bound("Show Assistant", #selector(BrowserWindowController.toggleAssistant(_:)), .assistant), .assistant))
        menu.addItem(featureItem(bound("Discreet Chat", #selector(BrowserWindowController.toggleDiscreetChat(_:)), .toggleDiscreetChat), .assistant))
        menu.addItem(featureItem(bound("Summarize Page", #selector(BrowserWindowController.summarizePage(_:)), .summarizePage), .assistant))
        menu.addItem(.separator())
        // Study tools, hidden while their feature is off.
        menu.addItem(featureItem(bound("Quiz Me on This Page", #selector(BrowserWindowController.quizMe(_:)), .quizMe), .quiz))
        menu.addItem(featureItem(bound("Review Cards", #selector(BrowserWindowController.reviewCards(_:)), .reviewCards), .quiz))
        menu.addItem(featureItem(bound("Explain Simply", #selector(BrowserWindowController.explainSimply(_:)), .explainSimply), .explainSimply))
        menu.addItem(featureItem(bound("Lecture Notes", #selector(BrowserWindowController.toggleLectureNotes(_:)), .toggleLectureNotes), .lectureMode))
        menu.addItem(featureItem(bound("Start Study Session", #selector(BrowserWindowController.toggleStudySession(_:)), .toggleStudySession), .studySessions))
        menu.addItem(bound("Cite This Page…", #selector(BrowserWindowController.citePage(_:)), .citePage))
        menu.addItem(bound("Find Due Dates", #selector(BrowserWindowController.findDueDates(_:)), .findDueDates))
        menu.addItem(.separator())
        menu.addItem(bound("Zoom In", #selector(BrowserWindowController.zoomInPage(_:)), .zoomIn))
        menu.addItem(bound("Zoom Out", #selector(BrowserWindowController.zoomOutPage(_:)), .zoomOut))
        menu.addItem(bound("Actual Size", #selector(BrowserWindowController.actualSizePage(_:)), .actualSize))
        menu.addItem(.separator())
        menu.addItem(bound("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), .fullScreen))
        return menu
    }

    private static func historyMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("Back", #selector(BrowserWindowController.goBackInTab(_:)), .back))
        menu.addItem(bound("Forward", #selector(BrowserWindowController.goForwardInTab(_:)), .forward))
        menu.addItem(.separator())
        menu.addItem(bound("Show All History", #selector(AppController.showHistory(_:)), .showHistory))
        menu.addItem(bound("Archived Tabs…", #selector(BrowserWindowController.showArchivedTabs(_:)), .archivedTabs))
        menu.addItem(bound("Rewind…", #selector(BrowserWindowController.showRewind(_:)), .rewind))
        menu.addItem(bound("Clear History…", #selector(AppController.clearHistory(_:)), .clearHistory))
        menu.addItem(bound("Clean Up…", #selector(AppController.showCleaner(_:)), .cleanUp))
        return menu
    }

    private static func bookmarksMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("Bookmark This Page", #selector(BrowserWindowController.toggleBookmark(_:)), .bookmark))
        menu.addItem(bound("Add to Favorites", #selector(BrowserWindowController.addPageToFavorites(_:)), .addToFavorites))
        return menu
    }

    /// Item titles for numbered Spaces are filled in with the Spaces' names when the menu opens
    /// (`BrowserWindowController.validateMenuItem`); unused numbers are hidden.
    private static func spacesMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(bound("New Space…", #selector(BrowserWindowController.newSpace(_:)), .newSpace))
        menu.addItem(bound("Export Space…", #selector(BrowserWindowController.exportWorkspace(_:)), .exportWorkspace))
        menu.addItem(bound("Import Space…", #selector(BrowserWindowController.importWorkspace(_:)), .importWorkspace))
        menu.addItem(bound("Edit Space…", #selector(BrowserWindowController.editSpace(_:)), .editSpace))
        menu.addItem(bound("Delete Space…", #selector(BrowserWindowController.deleteSpace(_:)), .deleteSpace))
        menu.addItem(.separator())
        menu.addItem(bound("Next Space", #selector(BrowserWindowController.showNextSpace(_:)), .nextSpace))
        menu.addItem(bound("Previous Space", #selector(BrowserWindowController.showPreviousSpace(_:)), .previousSpace))
        menu.addItem(featureItem(bound("Tidy Tabs…", #selector(BrowserWindowController.tidyTabs(_:)), .tidyTabs), .assistant))
        menu.addItem(featureItem(bound("Compare Tabs…", #selector(BrowserWindowController.compareTabs(_:)), .compareTabs), .assistant))
        menu.addItem(.separator())
        for number in 1...9 {
            let commands: [ShortcutAction] = [.spaceNumber1, .spaceNumber2, .spaceNumber3, .spaceNumber4, .spaceNumber5, .spaceNumber6, .spaceNumber7, .spaceNumber8, .spaceNumber9]
            let entry = bound("Space \(number)", #selector(BrowserWindowController.selectSpaceByNumber(_:)), commands[number - 1])
            entry.tag = number
            menu.addItem(entry)
        }
        return menu
    }

    private static func windowMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"))
        menu.addItem(item("Zoom", #selector(NSWindow.performZoom(_:))))
        menu.addItem(.separator())
        menu.addItem(bound("Rename Tab…", #selector(BrowserWindowController.renameCurrent(_:)), .renameCurrent))
        menu.addItem(bound("Tab Icon and Color…", #selector(BrowserWindowController.decorateCurrent(_:)), .decorateCurrent))
        menu.addItem(bound("Pin or Unpin Tab", #selector(BrowserWindowController.pinCurrent(_:)), .pinCurrent))
        menu.addItem(bound("Duplicate Tab", #selector(BrowserWindowController.duplicateCurrent(_:)), .duplicateCurrent))
        menu.addItem(bound("Close Duplicate Tabs", #selector(BrowserWindowController.closeDuplicates(_:)), .closeDuplicates))
        let sort = NSMenu()
        sort.addItem(bound("Domain", #selector(BrowserWindowController.sortByDomain(_:)), .sortByDomain))
        sort.addItem(bound("Oldest First", #selector(BrowserWindowController.sortByAge(_:)), .sortByAge))
        sort.addItem(bound("Newest First", #selector(BrowserWindowController.sortByNewest(_:)), .sortByNewest))
        sort.addItem(bound("Most Memory", #selector(BrowserWindowController.sortByMemory(_:)), .sortByMemory))
        menu.addItem(submenu("Sort Tabs", sort))
        menu.addItem(.separator())
        menu.addItem(bound("Show Next Tab", #selector(BrowserWindowController.showNextTab(_:)), .nextTab))
        menu.addItem(bound("Show Previous Tab", #selector(BrowserWindowController.showPreviousTab(_:)), .previousTab))
        for number in 1...9 {
            let title = number == 9 ? "Select Last Tab" : "Select Tab \(number)"
            let commands: [ShortcutAction] = [.tabNumber1, .tabNumber2, .tabNumber3, .tabNumber4, .tabNumber5, .tabNumber6, .tabNumber7, .tabNumber8, .tabNumber9]
            let entry = bound(title, #selector(BrowserWindowController.selectTabByNumber(_:)), commands[number - 1])
            entry.tag = number
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(bound("Downloads", #selector(BrowserWindowController.showDownloads(_:)), .downloads))
        menu.addItem(bound("Activity Monitor", #selector(AppController.showActivityMonitor(_:)), .activityMonitor))
        menu.addItem(bound("Panic Button", #selector(AppController.togglePanic(_:)), .panic))
        menu.addItem(bound("Lock Now", #selector(AppController.lockNow(_:)), .lockNow))
        menu.addItem(.separator())
        menu.addItem(item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:))))
        return menu
    }
}
