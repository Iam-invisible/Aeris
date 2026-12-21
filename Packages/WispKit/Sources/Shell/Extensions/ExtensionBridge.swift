import AppKit
import BrowserCore
import DesignSystem
import Extensions
import OSLog
import WebEngine
import WebKit

/// Connects WebKit's extension controller to Wisp's windows and tabs: answers its questions (which windows
/// are open, open a tab, show a popup, may this extension do X?) and tells it what changed.
///
/// It's created only when the controller is (the first extension that's on), so Wisp without extensions
/// never makes one. Tab events come from comparing snapshots of each window after a change
/// (`ExtensionTabChanges`), batched to once per run-loop turn.
private let log = Logger(subsystem: "com.wisp.browser", category: "Extensions")

@MainActor
final class ExtensionBridge: NSObject, WKWebExtensionControllerDelegate {
    let service: ExtensionsService
    let controller: WKWebExtensionController
    /// Regular and private windows, front to back.
    private let windows: () -> [BrowserWindowModel]
    private let openWindow: (_ isPrivate: Bool) -> BrowserWindowModel

    private var tabAdapters: [UUID: ExtensionTab] = [:]
    private var windowAdapters: [UUID: ExtensionWindow] = [:]
    private var snapshots: [UUID: ExtensionWindowSnapshot] = [:]
    private var pending: Set<UUID> = []
    private var flushScheduled = false
    /// Toolbar buttons popups open from, by extension id ("" is the extensions menu button).
    private var anchors: [(id: String, view: WeakView)] = []
    private var keyObserver: NSObjectProtocol?

    init(service: ExtensionsService, controller: WKWebExtensionController,
         windows: @escaping () -> [BrowserWindowModel], openWindow: @escaping (Bool) -> BrowserWindowModel) {
        self.service = service
        self.controller = controller
        self.windows = windows
        self.openWindow = openWindow
        super.init()
        controller.delegate = self
        // Windows that were already open count as known, without events (no extension was listening yet).
        for model in windows() { snapshots[model.id] = snapshot(of: model) }
        keyObserver = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil,
                                                             queue: .main) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                guard let self, let model = (window?.windowController as? BrowserWindowController)?.model else { return }
                guard !model.isDisposable else { return }
                self.controller.didFocusWindow(self.windowAdapter(for: model))
            }
        }
    }

    static func error(_ message: String) -> NSError {
        NSError(domain: "Wisp.Extensions", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    // MARK: Adapters

    func windowAdapter(for model: BrowserWindowModel) -> ExtensionWindow {
        if let existing = windowAdapters[model.id] { return existing }
        let adapter = ExtensionWindow(model: model, bridge: self)
        windowAdapters[model.id] = adapter
        return adapter
    }

    func tabAdapter(for id: UUID, in model: BrowserWindowModel) -> ExtensionTab {
        if let existing = tabAdapters[id], existing.model === model { return existing }
        let adapter = ExtensionTab(id: id, model: model, bridge: self)
        tabAdapters[id] = adapter
        return adapter
    }

    private var focusedModel: BrowserWindowModel? {
        if let model = (NSApp.keyWindow?.windowController as? BrowserWindowController)?.model { return model.isDisposable ? nil : model }
        return windows().first
    }

    // MARK: Events from the app

    func windowOpened(_ model: BrowserWindowModel) {
        controller.didOpenWindow(windowAdapter(for: model))
        snapshots[model.id] = ExtensionWindowSnapshot()
        tabsChanged(model)
    }

    func windowClosed(_ model: BrowserWindowModel) {
        let window = windowAdapter(for: model)
        for id in snapshots[model.id]?.order ?? [] {
            if let tab = tabAdapters.removeValue(forKey: id) { controller.didCloseTab(tab, windowIsClosing: true) }
        }
        controller.didCloseWindow(window)
        snapshots[model.id] = nil
        windowAdapters[model.id] = nil
        pending.remove(model.id)
    }

    /// Something about a window's tabs changed; work out what at the end of this run-loop turn.
    func tabsChanged(_ model: BrowserWindowModel) {
        pending.insert(model.id)
        guard !flushScheduled else { return }
        flushScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    private func flush() {
        flushScheduled = false
        let changed = pending
        pending.removeAll()
        for model in windows() where changed.contains(model.id) {
            guard let old = snapshots[model.id] else { continue }
            let new = snapshot(of: model)
            snapshots[model.id] = new
            send(ExtensionTabChanges.between(old, new), in: model)
        }
    }

    private func send(_ changes: ExtensionTabChanges, in model: BrowserWindowModel) {
        guard !changes.isEmpty else { return }
        for id in changes.closed {
            if let tab = tabAdapters.removeValue(forKey: id) { controller.didCloseTab(tab, windowIsClosing: false) }
        }
        for id in changes.opened { controller.didOpenTab(tabAdapter(for: id, in: model)) }
        for move in changes.moved {
            controller.didMoveTab(tabAdapter(for: move.id, in: model), from: move.from, in: windowAdapter(for: model))
        }
        for change in changes.changed {
            var properties: WKWebExtension.TabChangedProperties = []
            if change.properties.contains(.url) { properties.insert(.URL) }
            if change.properties.contains(.title) { properties.insert(.title) }
            if change.properties.contains(.loading) { properties.insert(.loading) }
            if change.properties.contains(.pinned) { properties.insert(.pinned) }
            controller.didChangeTabProperties(properties, for: tabAdapter(for: change.id, in: model))
        }
        if let activation = changes.activated {
            controller.didActivateTab(tabAdapter(for: activation.id, in: model),
                                      previousActiveTab: activation.previous.map { tabAdapter(for: $0, in: model) })
        }
    }

    private func snapshot(of model: BrowserWindowModel) -> ExtensionWindowSnapshot {
        let tabs = model.allTabs
        var states: [UUID: ExtensionTabState] = [:]
        for tab in tabs {
            states[tab.id] = ExtensionTabState(url: tab.url, title: tab.displayTitle, isLoading: tab.isLoading,
                                               isPinned: tab.isPinned)
        }
        return ExtensionWindowSnapshot(order: tabs.map(\.id), active: model.selectedTab?.id, tabs: states)
    }

    // MARK: Toolbar

    /// The extension's button was clicked: runs its action (a popup, or its background script's handler).
    func performAction(of id: String, in model: BrowserWindowModel?) {
        guard model?.isDisposable != true, let context = service.contexts[id] else { return }
        let tab = model.flatMap { model in model.selectedTab.map { tabAdapter(for: $0.id, in: model) } }
        log.debug("Running the action of \(id, privacy: .public)")
        model?.logExtension(context, url: model?.selectedTab?.url, action: "Toolbar action invoked")
        context.performAction(for: tab)
    }

    /// The extension's button state for the shown tab (icon, badge, title).
    func action(of id: String, in model: BrowserWindowModel?) -> WKWebExtension.Action? {
        guard model?.isDisposable != true, let context = service.contexts[id] else { return nil }
        let tab = model.flatMap { model in model.selectedTab.map { tabAdapter(for: $0.id, in: model) } }
        return context.action(for: tab)
    }

    /// Lets the toolbar say where an extension's popup should point. Pass "" for the extensions menu button.
    func registerAnchor(_ view: NSView, for id: String) {
        anchors.removeAll { $0.view.value == nil || $0.view.value === view }
        anchors.append((id, WeakView(view)))
    }

    /// Keyboard shortcuts extensions declared (`commands` in their manifest).
    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard (NSApp.keyWindow?.windowController as? BrowserWindowController)?.model.isDisposable != true else { return false }
        return service.contexts.values.contains { $0.performCommand(for: event) }
    }

    /// Items extensions add to a page's context menu, for the shown tab.
    func menuItems(in model: BrowserWindowModel) -> [NSMenuItem] {
        guard !model.isDisposable, let tab = model.selectedTab else { return [] }
        let adapter = tabAdapter(for: tab.id, in: model)
        return service.contexts.values.flatMap { $0.menuItems(for: adapter) }
    }

    // MARK: WKWebExtensionControllerDelegate

    func webExtensionController(_ controller: WKWebExtensionController,
                                openWindowsFor extensionContext: WKWebExtensionContext) -> [any WKWebExtensionWindow] {
        windows().map { windowAdapter(for: $0) }
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                focusedWindowFor extensionContext: WKWebExtensionContext) -> (any WKWebExtensionWindow)? {
        focusedModel.map { windowAdapter(for: $0) }
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openNewTabUsing configuration: WKWebExtension.TabConfiguration,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void) {
        let model = (configuration.window as? ExtensionWindow)?.model ?? focusedModel ?? openWindow(false)
        let parent = (configuration.parentTab as? ExtensionTab).flatMap { $0.model === model ? $0.id : nil }
        let tab = model.openNewTab(url: configuration.url, select: configuration.shouldBeActive,
                                   placement: parent.map { .after($0) })
        if configuration.shouldBePinned, !tab.isPinned { model.togglePin(tab.id) }
        if configuration.shouldBeActive { model.hostWindow?.makeKeyAndOrderFront(nil) }
        completionHandler(tabAdapter(for: tab.id, in: model), nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openNewWindowUsing configuration: WKWebExtension.WindowConfiguration,
                                for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void) {
        let model = openWindow(configuration.shouldBePrivate)
        // Existing tabs move over with their pages (Vimium's "W"). Private and regular windows don't swap.
        var moved: [(tab: BrowserTab, controller: TabWebController?)] = []
        for case let tab as ExtensionTab in configuration.tabs {
            guard let source = tab.model, source !== model, source.isPrivate == model.isPrivate,
                  let handed = source.handOff(tab.id) else { continue }
            moved.append(handed)
        }
        // Report the tabs as closed in their old windows before they open in the new one.
        if !moved.isEmpty { flush() }
        for handed in moved { model.adopt(handed.tab, controller: handed.controller) }
        for url in configuration.tabURLs { model.openNewTab(url: url) }
        if model.store.tabs.isEmpty == false { model.dismissCommandBar() }
        if let window = model.hostWindow, let frame = ExtensionWindowFrame.resolve(configuration.frame, current: window.frame) {
            window.setFrame(frame, display: true)
        }
        if configuration.shouldBeFocused { model.hostWindow?.makeKeyAndOrderFront(nil) }
        completionHandler(windowAdapter(for: model), nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                openOptionsPageFor extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        guard let url = extensionContext.optionsPageURL else {
            return completionHandler(Self.error("This extension has no options page."))
        }
        let model = focusedModel ?? openWindow(false)
        model.openNewTab(url: url)
        model.hostWindow?.makeKeyAndOrderFront(nil)
        completionHandler(nil)
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissions permissions: Set<WKWebExtension.Permission>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void) {
        let lines = ExtensionPermissionSummary.lines(permissions: Set(permissions.map(\.rawValue)), sitePatterns: [])
        ask(extensionContext, lines: lines) { [weak self] allowed in
            completionHandler(allowed ? permissions : [], nil)
            self?.savePermissionsSoon(of: extensionContext)
        }
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissionToAccess urls: Set<URL>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<URL>, Date?) -> Void) {
        let patterns = Set(urls.compactMap { url in url.host().map { "*://\($0)/*" } })
        ask(extensionContext, lines: ExtensionPermissionSummary.lines(permissions: [], sitePatterns: patterns)) { [weak self] allowed in
            if let owner = (tab as? ExtensionTab)?.model, owner.settings.settings.privacy.logsExtensions {
                for url in urls.prefix(200) {
                    owner.logExtension(extensionContext, url: url, action: allowed ? "Site access allowed" : "Site access denied")
                }
            }
            completionHandler(allowed ? urls : [], nil)
            self?.savePermissionsSoon(of: extensionContext)
        }
    }

    func webExtensionController(_ controller: WKWebExtensionController,
                                promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
                                in tab: (any WKWebExtensionTab)?, for extensionContext: WKWebExtensionContext,
                                completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void) {
        let lines = ExtensionPermissionSummary.lines(permissions: [], sitePatterns: Set(matchPatterns.map { $0.string }))
        ask(extensionContext, lines: lines) { [weak self] allowed in
            if let owner = (tab as? ExtensionTab)?.model, owner.settings.settings.privacy.logsExtensions {
                for pattern in matchPatterns.prefix(200) {
                    owner.privacy.extensionEvent(extensionContext.webExtension.displayName ?? "Extension",
                                                 host: pattern.host ?? "All sites",
                                                 action: allowed ? "Site permission granted" : "Site permission declined")
                }
            }
            completionHandler(allowed ? matchPatterns : [], nil)
            self?.savePermissionsSoon(of: extensionContext)
        }
    }

    func webExtensionController(_ controller: WKWebExtensionController, didUpdate action: WKWebExtension.Action,
                                forExtensionContext context: WKWebExtensionContext) {
        service.noteActionChanged()
    }

    func webExtensionController(_ controller: WKWebExtensionController, presentActionPopup action: WKWebExtension.Action,
                                for context: WKWebExtensionContext,
                                completionHandler: @escaping ((any Error)?) -> Void) {
        guard let popover = action.popupPopover else {
            log.error("No popup popover to show")
            return completionHandler(Self.error("No popup to show."))
        }
        guard let (view, rect) = anchor(for: context) else {
            log.error("No anchor for the popup")
            return completionHandler(Self.error("No window to show it in."))
        }
        log.debug("Showing a popup from \(String(describing: type(of: view)), privacy: .public), hidden: \(view.isHiddenOrHasHiddenAncestor)")
        popover.behavior = .transient
        popover.show(relativeTo: rect, of: view, preferredEdge: .maxY)
        completionHandler(nil)
    }

    // MARK: Helpers

    /// The extension's own toolbar button in the key window, else the extensions menu button, else the
    /// window's top corner.
    private func anchor(for context: WKWebExtensionContext) -> (NSView, NSRect)? {
        let id = service.id(of: context) ?? ""
        let window = NSApp.keyWindow ?? focusedModel?.hostWindow
        let live = anchors.compactMap { entry in entry.view.value.map { (entry.id, $0) } }
            .filter { $0.1.window === window && !$0.1.isHiddenOrHasHiddenAncestor }
        if let view = live.first(where: { $0.0 == id })?.1 ?? live.first(where: { $0.0 == "" })?.1 {
            return (view, view.bounds)
        }
        guard let content = window?.contentView else { return nil }
        let corner = content.isFlipped ? NSRect(x: content.bounds.maxX - 60, y: 8, width: 1, height: 1)
            : NSRect(x: content.bounds.maxX - 60, y: content.bounds.maxY - 8, width: 1, height: 1)
        return (content, corner)
    }

    /// Asks the user (as a sheet on the front window) whether an extension may have more access.
    private func ask(_ context: WKWebExtensionContext, lines: [String], answer: @escaping (Bool) -> Void) {
        let name = context.webExtension.displayName ?? "This extension"
        let details = lines.isEmpty ? ["Use more of \(Brand.name)'s features"] : lines
        var alert = WispAlert("Allow “\(name)” to do more?",
                              message: "It's asking to:\n" + details.map { "• \($0)" }.joined(separator: "\n"),
                              actions: [.init("Don't allow", role: .cancel), .init("Allow", role: .primary)])
        alert.image = context.webExtension.icon(for: CGSize(width: 64, height: 64))
        WispAlertCenter.run(alert, in: NSApp.keyWindow ?? focusedModel?.hostWindow) { answer($0.action == 1) }
    }

    /// WebKit updates the context after the completion handler runs, so save on the next turn.
    private func savePermissionsSoon(of context: WKWebExtensionContext) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.service.savePermissions(of: context) }
        }
    }
}

/// A weak reference to a view, for the anchor list.
private struct WeakView {
    weak var value: NSView?
    init(_ value: NSView) { self.value = value }
}
