import AppKit
import BrowserCore
import Extensions
import SwiftUI
import WebEngine
import WebKit

/// Stock launcher. Only the signed catalog crosses the boundary from the package build.
public enum WispApp {
    @MainActor
    public static func run(onLaunch: (@MainActor () -> Void)? = nil) {
        let root = Brand.applicationSupportURL.appending(path: "Mods")
        let feed = Bundle.main.url(forResource: "StockCatalog", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? ModFeed.load($0) }
        let catalog = feed ?? ModFeed(source: nil, items: [])
        if CommandLine.arguments.contains(RuleService.flag) { RuleService.helper(feed: catalog, root: root) }
        let app = NSApplication.shared
        let delegate = StockApplication(shelf: ModShelf(feed: catalog, root: root))
        delegate.onLaunch = onLaunch
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class StockApplication: NSObject, NSApplicationDelegate {
    // A configured Sparkle distribution owns its update menu and scheduling.
    var usesGitHubUpdates: Bool { onLaunch == nil && AppUpdates.installed != nil }
    lazy var updates = AppUpdates.installed.map { AppUpdates(version: $0) }
    let shelf: ModShelf
    var windows: [StockWindow] = []
    var onLaunch: (@MainActor () -> Void)?
    var current: StockWindow? { windows.first { $0.host.isKeyWindow } ?? windows.first }
    let library: LibraryDatabase?
    lazy var extensions = ExtensionsService(root: Brand.applicationSupportURL.appending(path: "Extensions"),
                                           applicationNameForUserAgent: UserAgent.applicationName)
    var bookmarks = [Bookmark]()
    var started = false
    var installingUpdate = false
    var pending: [URL] = []
    init(shelf: ModShelf, libraryURL: URL? = Brand.applicationSupportURL.appending(path: "Library.sqlite")) {
        self.shelf = shelf
        library = try? LibraryDatabase(url: libraryURL)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let token = ProcessInfo.processInfo.environment[UpdateChannel.key] {
            unsetenv(UpdateChannel.key)
            Task {
                // Let Launch Services return the new PID before asking the parent for its windows.
                guard let session = try? await Task.detached(operation: { try UpdateChannel.receive(token) }).value
                else { exit(1) }
                while kill(session.parent, 0) == 0 { try? await Task.sleep(for: .milliseconds(50)) }
                start(restoring: session)
            }
        } else { start(restoring: nil) }
    }

    private func start(restoring session: UpdateSession?) {
        NSApp.mainMenu = menu()
        onLaunch?()
        DownloadManager.shared.configure(file: DownloadsFile(url: Brand.applicationSupportURL.appending(path: "downloads.json")),
                                         retention: .oneMonth)
        extensions.onControllerCreated = { [weak self] controller in
            WebProfile.extensionController = controller
            controller.delegate = self
        }
        extensions.start()
        shelf.windows = { [weak self] in self?.windows ?? [] }
        NotificationCenter.default.addObserver(self, selector: #selector(space(_:)), name: .init("WispOpenSpace"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(focus(_:)), name: .init("WispHideChrome"), object: nil)
        Task {
            await shelf.start()
            if shelf.items.isEmpty { shelf.problem = "The mod catalog is missing. Rebuild \(Brand.name) with its catalog." }
            await refresh()
            let window = session?.restore(in: self) ?? open()
            started = true
            if session == nil && !UserDefaults.standard.bool(forKey: "wisp.stock.intro") { window.section = .welcome }
            for url in pending { window.newTab(url) }
            pending = []
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func focus(_ note: Notification) {
        guard let host = note.object as? NSWindow, let window = windows.first(where: { $0.host === host }),
              window.panel?.0.id == "tool.focus" else { return }
        window.panel = nil
        window.hidden = true
    }

    @objc private func space(_ note: Notification) {
        guard let id = note.object as? UUID, let title = note.userInfo?["name"] as? String,
              shelf.activeTools.contains(where: { $0.id == "tool.spaces" }) else { return }
        if let existing = windows.first(where: { $0.spaceID == id }) { existing.host.makeKeyAndOrderFront(nil); return }
        open(profile: .isolated(spaceID: id), title: title, spaceID: id)
    }

    func refresh() async {
        bookmarks = (try? await library?.allBookmarks()) ?? []
        for window in windows { window.bookmarks = bookmarks }
    }

    @discardableResult
    func open(profile: WebProfile = .standard, title: String = Brand.name, spaceID: UUID? = nil,
              restoring saved: UpdateSession.Window? = nil) -> StockWindow {
        let window = StockWindow(app: self, profile: profile, spaceID: spaceID)
        windows.append(window)
        shelf.blocking.apply(profile)
        window.show(title, restoring: saved)
        if !profile.isPrivate { extensions.controller?.didOpenWindow(window) }
        return window
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard started else { pending += urls; return }
        let window = windows.first { $0.profile === WebProfile.standard } ?? open()
        for url in urls where ["http","https","file"].contains(url.scheme) { window.newTab(url) }
        window.host.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag && started { open() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        for window in windows { window.persist() }
        DownloadManager.shared.saveNow()
        shelf.blocking.stop()
    }
    func applicationDidResignActive(_ notification: Notification) { shelf.effects.activate(false) }
    func applicationDidBecomeActive(_ notification: Notification) { shelf.effects.activate(true) }

    private func menu() -> NSMenu {
        let menu = NSMenu()
        func group(_ name: String) -> NSMenu {
            let sub = NSMenu(title: name)
            menu.addItem(withTitle: name, action: nil, keyEquivalent: "").submenu = sub
            return sub
        }
        func add(_ sub: NSMenu, _ name: String, _ key: String, _ mask: NSEvent.ModifierFlags = .command,
                 _ selector: Selector? = nil) {
            let item = sub.addItem(withTitle: name, action: selector ?? #selector(command(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = mask
            if selector == nil { item.target = self }
        }
        let app = group(Brand.name)
        if usesGitHubUpdates {
            add(app, "Check for Updates…", "")
            add(app, "What’s New", "")
            app.addItem(.separator())
        }
        add(app, "Settings", ",")
        add(app, "Hide \(Brand.name)", "h", .command, #selector(NSApplication.hide(_:)))
        add(app, "Quit \(Brand.name)", "q", .command, #selector(NSApplication.terminate(_:)))
        let file = group("File")
        add(file, "New tab", "t")
        add(file, "New window", "n")
        add(file, "New private window", "n", [.shift,.command])
        add(file, "Close tab", "w")
        add(file, "Close window", "w", [.shift,.command])
        let edit = group("Edit")
        for (title, key, action) in [("Undo","z","undo:"),("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
            add(edit, title, key, .command, NSSelectorFromString(action))
        }
        add(edit, "Find", "f")
        let view = group("View")
        for (title, key) in [("Address bar","l"),("Reload","r"),("Back","["),("Forward","]"),("Bookmark page","d"),("Zoom in","="),("Zoom out","-"),("Actual size","0")] {
            add(view, title, key)
        }
        add(view,"Show controls","\u{1b}",[])
        add(view,"Next tab","\t",.control)
        add(view,"Previous tab","\t",[.control,.shift])
        add(view,"History","y")
        add(view,"Bookmarks","b",[.command,.shift])
        add(view,"Downloads","j")
        add(group("Mods"),"Mods","m",[.shift,.command])
        NSApp.windowsMenu = group("Window")
        return menu
    }

    @objc private func command(_ sender: NSMenuItem) {
        guard started else { return }
        switch sender.title {
        case "Check for Updates…": (current ?? open()).updatePrompt = .check
        case "What’s New": (current ?? open()).updatePrompt = .notes
        case "New window": open()
        case "New private window": open(profile: .makePrivate(disposable: true), title: "Private")
        case "Close window": current?.host.performClose(nil)
        default: (current ?? open()).command(sender.title)
        }
    }
}
