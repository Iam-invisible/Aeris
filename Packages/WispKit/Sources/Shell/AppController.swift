import AppKit
import Assistant
import BrowserCore
import DarkMode
import Observation
import DesignSystem
import Extensions
import MediaControls
import MiniPlayer
import Passwords
import Shields
import WebEngine
import WebKit

/// The app delegate: owns settings, windows, session saving and the Control-Tab key monitor.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let settings = SettingsStore()
    let library = Library()
    private lazy var libraryMenus = LibraryMenus(library: library) { [weak self] url in self?.open(url) }
    private var windowControllers: [BrowserWindowController] = []
    private var closedWindows: [(layout: WindowSnapshot, zen: Bool, panel: SidePanel?)] = []

    @objc func restoreWindow(_ sender: Any?) {
        guard !isPanicking, let entry = closedWindows.popLast() else { return }
        var saved = entry.layout.renamingTabs { _ in UUID() }
        saved.id = UUID()
        let model = openWindow(snapshot: saved).model
        if let panel = entry.panel, model.isEnabled(panel.feature), !model.isLockedOut { model.sidePanel = panel }
        if entry.zen { model.toggleZen() }
    }
    private let sessionFile = SessionFile(url: Brand.applicationSupportURL.appendingPathComponent("session.json"))
    private let sessionQueue = DispatchQueue(label: "wisp.session", qos: .utility)
    private var saveTask: Task<Void, Never>?
    /// Set in benchmark mode (`Tools/bench`): no session restore, saving or tab sleep timer.
    private var benchmark: BenchmarkRunner?
    private var keyMonitor: Any?
    private var scrollMonitor: Any?
    private var spaceSwipe = SpaceSwipeTracker()
    /// True while a swipe that began over a sidebar is in progress.
    private var isTrackingSpaceSwipe = false
    /// Profiles of Spaces that keep their own data, made the first time one is shown and shared by all windows.
    private var spaceProfiles: [UUID: WebProfile] = [:]
    /// What Settings edits, shared by every window's Settings page (made when Settings first opens).
    private lazy var settingsContext = SettingsContext(
        settings: settings, shields: shields, stats: shieldsStats, performance: performance,
        siteTime: { [weak self] in self?.powerTools.siteTime },
        pageWatches: { [weak self] in
            guard let self else { return nil }
            if let store = self.loadedPageWatches { return store }
            return FileManager.default.fileExists(atPath: PageWatchStore.defaultFileURL.path) ? self.pageWatches : nil
        },
        boosts: { [weak self] in self?.powerTools.boosts },
        studyTools: { [weak self] in self?.powerTools.studyIfLoaded },
        miniPlayer: { [weak self] in self?.loadedMiniPlayer },
        vpn: { [weak self] in self?.loadedVPN },
        extensions: extensions, importer: importer,
        passwords: { [unowned self] in self.passwords },
        openURL: { [weak self] url in self?.open(url, newTab: true) },
        deleteSpace: { [weak self] space in self?.confirmDelete(space, from: nil) },
        runSetup: { [weak self] in self?.showOnboarding(isRerun: true) },
        library: library,
        openCleaner: { [weak self] in self?.showAppPage(.cleaner) })
    /// Activity Monitor's sampler, shared by every window's page; it runs while at least one window shows it.
    private var activityModel: ActivityMonitorModel?
    private var activityViewers = 0
    /// Clean up's model, made the first time the page opens.
    private var loadedCleaner: CleanerModel?
    private var onboardingWindowController: OnboardingWindowController?
    /// Import from other browsers; made the first time setup or Settings ▸ Import needs it.
    private lazy var importer = BrowserImportModel(library: library, settings: settings, extensions: extensions) { [weak self] in
        guard let self else { fatalError("The app delegate outlives the importer") }
        return (self.frontmostRegularWindow ?? self.openWindow()).model
    }
    let systemMonitor = SystemMonitor()
    let shields = ShieldsService()
    let shieldsStats = ShieldsStatsStore()
    /// The rule lists every profile should use (from `shields`).
    private var ruleLists: [WKContentRuleList] = []
    private var genericHiding = GenericHidingIndex()
    private var scriptlets = ScriptletIndex()
    /// Bumped whenever `shields` hands over new rules (list names stay the same when their content changes).
    private var rulesVersion = 0
    /// The memory gauge and battery estimate, shared by every window and Settings.
    let performance = PerformanceState()
    private lazy var tabSleep = TabSleepCoordinator(settings: settings, monitor: systemMonitor,
                                                    performance: performance) { [weak self] in
        self?.windowControllers.map(\.model) ?? []
    }
    /// Tabs closed by auto-archive, shared by every regular window. Loaded the first time it's needed.
    private var loadedTabArchive: TabArchiveStore?
    private var tabArchive: TabArchiveStore {
        if let loadedTabArchive { return loadedTabArchive }
        let store = TabArchiveStore(file: TabArchiveFile(url: Brand.applicationSupportURL.appendingPathComponent("archive.json")))
        loadedTabArchive = store
        return store
    }
    /// Open mini windows (links from other apps, when that's the setting).
    private var miniWindows: [MiniWindowController] = []
    private var clickMonitor: Any?
    /// Installed extensions. Reads one small file at launch; WebKit's controller only exists once one is on.
    let extensions = ExtensionsService(root: Brand.applicationSupportURL.appendingPathComponent("Extensions"),
                                       applicationNameForUserAgent: UserAgent.applicationName)
    /// Made together with the extension controller.
    private(set) var extensionBridge: ExtensionBridge?
    /// Saved passwords. Made the first time a page's sign-in field, Settings or setup needs them; the vault
    /// itself is read even later, when a login is first looked up.
    private var loadedPasswords: PasswordManager?
    var passwords: PasswordManager {
        if let loadedPasswords { return loadedPasswords }
        let manager = PasswordManager()
        manager.allowsSuggestions = { page in
            guard let window = page.window, window.isKeyWindow,
                  let browser = window.windowController as? BrowserWindowController,
                  let responder = window.firstResponder as? NSView,
                  responder === page || responder.isDescendant(of: page) else { return false }
            return browser.model.allowsPasswordSuggestions
        }
        manager.openSettings = { [weak self] in self?.showSettings(pane: .passwords) }
        loadedPasswords = manager
        return manager
    }

    /// Page watch's watches and background checks. Made at launch only if there are watches.
    private var loadedPageWatches: PageWatchStore?
    var pageWatches: PageWatchStore {
        if let loadedPageWatches { return loadedPageWatches }
        let store = PageWatchStore { [weak self] url in self?.open(url, newTab: true) }
        loadedPageWatches = store
        return store
    }

    /// The Spotify mini player, made while the feature is on (it only listens for Spotify's broadcast).
    private var loadedMiniPlayer: SpotifyPlayer?
    /// Proton VPN's status and switch, made while the feature is on (it only listens to macOS).
    private var loadedVPN: ProtonVPN?
    /// Mods' page styles, sounds and ambience, made only while the feature is on and a mod is picked.
    private var loadedMods: ModsController?
    /// What `observeMods` last applied.
    private var appliedMods: (settings: ModSettings, featureOn: Bool)?

    /// Boosts, notes, clipboard history and focus, shared by every window.
    private lazy var powerTools: PowerTools = {
        let tools = PowerTools(settings: settings)
        tools.isPrivateWindowInFront = { [weak self] in self?.keyWindowController?.model.isPrivate ?? false }
        tools.boostsChanged = { [weak self] store in
            self?.windowControllers.forEach { $0.model.refreshBoostedPages(store) }
        }
        tools.configureSiteTime = { [weak self] tracker in
            tracker.frontPage = {
                guard let model = self?.keyWindowController?.model, model.appPage == nil,
                      let url = model.selectedTab?.url else { return nil }
                return (model, url)
            }
            tracker.onTimeUp = { model, limit in model.timeRanOut(limit) }
        }
        return tools
    }()

    // MARK: Launch & quit

    var onLaunch: (@MainActor () -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        ModsMenu.shared.settings = settings
        NSApp.mainMenu = MainMenu.build(menuDelegate: libraryMenus)
        PageDialogs.present = Self.presentPageDialog
        PageDialogs.decidePermission = { [settings] request, window in
            await SitePermissionPrompt.decide(request, settings: settings, in: window)
        }
        PageMenuPresenter.install()
        if !PasskeySupport.isAvailable {
            // Sites would otherwise offer passkeys that WebKit can't create or use in this build.
            WebProfile.setFeatureScript(PasskeyFallbackScript.userScript(), named: PasskeyFallbackScript.scriptName)
        }
        let benchmarkConfig = BenchmarkRunner.Config.fromEnvironment()
        startShields(allowUpdates: benchmarkConfig == nil)
        if let benchmarkConfig {
            startBenchmark(benchmarkConfig)
            return
        }
        observePrivacy()
        settings.update { $0.discovery.markLaunch(at: .now) } // first-use hints pace themselves by launches
        let isolatedSpaces = Set(settings.settings.spaces.filter(\.isolatesData).map(\.id))
        Task { await WebProfile.removeOrphanedIsolatedData(keeping: isolatedSpaces) }
        startExtensions() // before any web view exists, so restored tabs get content scripts
        observeAppearance()
        observePageFeatures()
        observeMods()
        if settings.settings.vpn.connectsOnLaunch { loadedVPN?.turnOn(quietly: true) }
        observeShortcuts()
        library.onHistoryClear = { [weak self] in self?.closedWindows.removeAll() }
        startDownloadsList()
        if ScheduledDownloads.hasPlans { configureSchedule() }
        observeAssistantModes()
        Conveniences.shared.windows = { [weak self] in self?.windowControllers.map(\.model) ?? [] }
        startForgettingSites()
        AppLock.shared.start(settings: settings)
        observeConveniences()
        if !settings.settings.hasCompletedSetup || UserDefaults.standard.bool(forKey: "WispShowOnboarding") {
            showOnboarding(isRerun: false)
        } else {
            restoreSessionOrOpenWindow()
            // Retry after an interrupted handoff, or an update that staged another film.
            Task { await FirstRunFilm.shared.discard() }
        }
        installKeyMonitor()
        installScrollMonitor()
        installClickMonitor()
        tabSleep.onArchive = { [weak self] archived in self?.tabArchive.add(archived) }
        systemMonitor.onPressureRise = { [weak self] _ in
            guard let self else { return }
            self.windowControllers.forEach { $0.model.cancelPrerender() }
            Task { await self.tabSleep.runPass() }
        }
        systemMonitor.onPowerSourceChange = { [weak self] _ in
            guard let self else { return }
            self.applyBatterySaver()
            Task { await self.tabSleep.runPass() }
        }
        systemMonitor.start()
        tabSleep.start()
        observePerformanceSettings()
        applyPrefetchSettings()
        onLaunch?()
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openWindow() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard benchmark == nil else { return }
        saveTask?.cancel()
        saveNow(synchronously: true)
        Rewind.shared.finish()
        shieldsStats.saveNow()
        loadedTabArchive?.saveNow()
        loadedPasswords?.flush()
        powerTools.flush()
        Conveniences.shared.flush()
        DownloadManager.shared.saveNow()
    }

    /// Links from other apps (Wisp as default browser) and opened .html files. Routing rules can send a
    /// site to a Space; otherwise the "Links from other apps" setting picks a new tab or a mini window.
    func application(_ application: NSApplication, open urls: [URL]) {
        let current = settings.settings
        for url in urls {
            switch LinkRouter.destination(for: url, rules: current.linkRoutingRules, spaces: current.spaces,
                                          defaultTarget: current.externalLinks) {
            case .miniWindow:
                openMiniWindow(url)
            case .newTab(let spaceID):
                let target = frontmostRegularWindow ?? openWindow()
                if let spaceID { target.model.switchSpace(to: spaceID) }
                target.model.openNewTab(url: url)
                target.window?.makeKeyAndOrderFront(nil)
            }
        }
        NSApp.activate()
    }

    // MARK: Mini windows

    private func openMiniWindow(_ url: URL) {
        let mini = MiniWindowController(url: url, profile: .standard, library: library, settings: settings)
        mini.onOpenInWisp = { [weak self] controller in
            guard let self else { return }
            let target = self.frontmostRegularWindow ?? self.openWindow()
            target.model.adoptFromMiniWindow(controller)
            target.window?.makeKeyAndOrderFront(nil)
        }
        mini.onOpenInNewTab = { [weak self] url in self?.open(url, newTab: true) }
        mini.popupHost = { [weak self] controller, configuration, inBackground in
            guard let self else { return nil }
            let target = self.frontmostRegularWindow ?? self.openWindow()
            target.window?.makeKeyAndOrderFront(nil)
            return target.model.tabController(controller, createPopupWith: configuration, inBackground: inBackground)
        }
        mini.onClose = { [weak self, weak mini] in self?.miniWindows.removeAll { $0 === mini } }
        miniWindows.append(mini)
        // Cascade from the last one so several don't stack exactly.
        if let previous = miniWindows.dropLast().last?.window, let window = mini.window {
            window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: previous.frame.minX, y: previous.frame.maxY)))
        }
        mini.showWindow(nil)
        mini.window?.makeKeyAndOrderFront(nil)
    }

    private func restoreSessionOrOpenWindow(under cloud: CloudReveal? = nil) {
        if settings.settings.restoreSessionOnLaunch, let session = sessionFile.load(), !session.windows.isEmpty {
            for window in session.windows { openWindow(snapshot: window, under: cloud) }
            scheduleSave() // replaces a file from before sent forms were left out
        } else {
            openWindow(under: cloud)
        }
    }

    // MARK: Windows

    @discardableResult
    func openWindow(snapshot: WindowSnapshot? = nil, isPrivate: Bool = false, disposable: Bool = false,
                    under cloud: CloudReveal? = nil) -> BrowserWindowController {
        // A first private window has nothing to hide yet.
        if isPrivate, !windowControllers.contains(where: { $0.model.isPrivate }) { AppLock.shared.open(.privateWindows) }
        // A new window opens on the Space you're looking at.
        let initialSpace = snapshot == nil ? frontmostRegularWindow?.model.spaceID : nil
        let model = BrowserWindowModel(id: snapshot?.id ?? UUID(), privateProfile: isPrivate ? WebProfile.makePrivate(disposable: disposable) : nil,
                                       profileForSpace: { [weak self] space in self?.profile(for: space) ?? .standard },
                                       settings: settings, library: library, snapshot: snapshot,
                                       initialSpaceID: initialSpace)
        model.onSessionChange = { [weak self] in self?.scheduleSave() }
        if !disposable {
            model.onTabsChange = { [weak self, weak model] in
                guard let self, let model else { return }
                self.extensionBridge?.tabsChanged(model)
            }
            model.extensions = extensions
            model.extensionBridgeProvider = { [weak self] in self?.extensionBridge }
        }
        model.openTabsProvider = { [weak self, weak model] in
            guard let self, let model else { return [] }
            return self.openTabs(visibleFrom: model)
        }
        model.switchToTabHandler = { [weak self] info in self?.switchTo(info) }
        model.powerTools = powerTools
        if !isPrivate {
            model.pageWatchesProvider = { [unowned self] in self.pageWatches }
            model.clipboardProvider = { [weak self] in self?.powerTools.clipboard?.history }
        }
        model.copyFromClipboardHistory = { [weak self] text in self?.powerTools.clipboard?.copy(text: text) }
        model.systemConditions = { [weak self] in self?.systemMonitor.conditions ?? SystemConditions() }
        model.performance = performance
        model.miniPlayer = loadedMiniPlayer
        model.vpn = loadedVPN
        if isPrivate, settings.settings.vpn.connectsForPrivateWindows { loadedVPN?.turnOn(quietly: true) }
        model.shields = shields
        model.deleteSpaceHandler = { [weak self, weak model] space in self?.confirmDelete(space, from: model) }
        model.appPageServices = appPageServices
        model.onTogglePanic = { [weak self] in self?.togglePanic(nil) }
        // A window opened while the panic is on is covered too.
        if let page = windowControllers.lazy.compactMap({ $0.model.panicCover?.page }).first {
            model.beginPanic(page: page)
        }
        if !isPrivate, benchmark == nil { model.tabArchiveProvider = { [weak self] in self?.tabArchive } }
        if isPrivate {
            applyPrefetch(to: model.profile)
            applyShields(to: model.profile)
        }

        let controller = BrowserWindowController(model: model, frame: snapshot?.frame)
        controller.beforeClose = { [weak self, weak model] in
            guard let self, let model, !model.isPrivate, !model.isLockedOut, model.panicCover == nil,
                  self.benchmark == nil, !model.allTabs.isEmpty else { return }
            let copy = model.snapshot().forReopening()
            self.closedWindows.append((copy, model.isZen, model.sidePanel))
            if self.closedWindows.count > 5 { self.closedWindows.removeFirst() }
        }
        controller.onClose = { [weak self, weak controller] in
            guard let self, let controller else { return }
            self.windowControllers.removeAll { $0 === controller }
            controller.model.privacyStorage?.close()
            if !disposable { self.extensionBridge?.windowClosed(controller.model) }
            if controller.model.isPrivate, !self.windowControllers.contains(where: { $0.model.isPrivate }) {
                DownloadManager.shared.forgetPrivateDownloads()
            }
            SiteForgetter.shared.somethingClosed()
            // Keep the last regular window's tabs on disk so relaunching continues where you left off.
            if self.windowControllers.contains(where: { !$0.model.isPrivate }) { self.scheduleSave() }
        }
        windowControllers.append(controller)
        if let cloud, let window = controller.window { cloud.prepare(window) }
        controller.showWindow(nil)
        if model.store.tabs.isEmpty { model.presentCommandBar(.newTab) }
        if !disposable { extensionBridge?.windowOpened(model) }
        return controller
    }

    // MARK: Extensions

    private func startExtensions() {
        extensions.onControllerCreated = { [weak self] controller in
            guard let self else { return }
            WebProfile.extensionController = controller
            self.extensionBridge = ExtensionBridge(
                service: self.extensions, controller: controller,
                windows: { [weak self] in self?.browserWindowModels.filter { !$0.isDisposable } ?? [] },
                openWindow: { [weak self] isPrivate in
                    guard let self else { fatalError("The app delegate outlives every extension") }
                    return self.openWindow(isPrivate: isPrivate).model
                })
        }
        extensions.start()
    }

    /// Every browser window's model, front to back.
    private var browserWindowModels: [BrowserWindowModel] {
        let ordered = NSApp.orderedWindows.compactMap { $0.windowController as? BrowserWindowController }
            .filter { window in windowControllers.contains { $0 === window } }
        let rest = windowControllers.filter { window in !ordered.contains { $0 === window } }
        return (ordered + rest).map(\.model)
    }

    private var keyWindowController: BrowserWindowController? {
        NSApp.keyWindow?.windowController as? BrowserWindowController
    }

    private var frontmostRegularWindow: BrowserWindowController? {
        if let key = keyWindowController, !key.model.isPrivate { return key }
        return NSApp.orderedWindows.lazy.compactMap { $0.windowController as? BrowserWindowController }
            .first { !$0.model.isPrivate }
    }

    /// Tabs the command bar may offer to switch to: same browsing mode and same website data only (a Space
    /// with its own logins doesn't offer the shared Spaces' tabs, and the other way round), and a private
    /// window only sees its own tabs. The asking window comes first.
    func otherLayouts(in space: UUID, excluding model: BrowserWindowModel) -> [SpaceTabsSnapshot] {
        regularWindows.compactMap { window in
            guard window.model !== model, !window.model.isSpaceHidden(space), window.model.panicCover == nil else { return nil }
            return window.model.snapshot().spaces?.first { $0.spaceID == space }
        }
    }

    private func openTabs(visibleFrom model: BrowserWindowModel) -> [OpenTabInfo] {
        let profileID = model.profile.id
        guard !model.isPrivate else { return model.openTabInfos().filter { $0.profileID == profileID } }
        let others = windowControllers.map(\.model).filter { !$0.isPrivate && $0 !== model }
        return (model.openTabInfos() + others.flatMap { $0.openTabInfos() }).filter { $0.profileID == profileID }
    }

    // MARK: Spaces

    /// The website data a Space uses: the shared profile, or the Space's own (created once, then cached).
    private func profile(for space: Space) -> WebProfile {
        guard space.isolatesData else { return .standard }
        if let existing = spaceProfiles[space.id] { return existing }
        let profile = WebProfile.isolated(spaceID: space.id)
        spaceProfiles[space.id] = profile
        if benchmark == nil { profile.onBlockedRequest = { [weak self] url in self?.shieldsStats.record(url) } }
        applyPrefetch(to: profile)
        applyShields(to: profile)
        return profile
    }

    /// Asks before deleting a Space, then closes its tabs in every window, removes it, and (for a Space with
    /// its own data) deletes its cookies and site data from disk.
    private func confirmDelete(_ space: Space, from model: BrowserWindowModel?) {
        let spaces = settings.settings.spaces
        guard spaces.count > 1, let fallback = SpaceList.fallback(afterRemoving: space.id, from: spaces) else { return }
        let tabCount = windowControllers.reduce(0) { $0 + $1.model.tabCount(inSpace: space.id) }
        var details: [String] = []
        if tabCount > 0 { details.append(tabCount == 1 ? "Its tab will close." : "Its \(tabCount) tabs will close.") }
        if space.isolatesData { details.append("Its cookies, logins and site data will be deleted.") }
        details.append("This can't be undone.")
        let alert = WispAlert("Delete “\(space.name)”?", message: details.joined(separator: " "),
                              actions: [.init("Cancel", role: .cancel), .init("Delete Space", role: .destructive)])
        WispAlertCenter.run(alert, in: model?.hostWindow ?? NSApp.keyWindow) { [weak self] response in
            guard response.action == 1 else { return }
            guard space.isLocked else { self?.deleteSpace(space, fallback: fallback.id); return }
            // A locked Space's tabs are yours alone, so deleting them needs the same Touch ID as seeing them.
            Task { @MainActor in
                guard await AppLock.shared.confirmOwner("delete the \u{201C}\(space.name)\u{201D} Space") else { return }
                self?.deleteSpace(space, fallback: fallback.id)
            }
        }
    }

    /// A page's `alert()`, `confirm()` or `prompt()` as a Wisp dialog in the tab's window.
    private static func presentPageDialog(_ dialog: PageDialog, in window: NSWindow?) async -> String? {
        var alert = WispAlert(dialog.title, message: dialog.message, actions: [.init("OK", role: .primary)])
        switch dialog.kind {
        case .alert: break
        case .confirm:
            alert.actions = [.init("Cancel", role: .cancel), .init("OK", role: .primary)]
        case .prompt(let text):
            alert.actions = [.init("Cancel", role: .cancel), .init("OK", role: .primary)]
            alert.field = ("", text)
        }
        let response = await WispAlertCenter.run(alert, in: window)
        guard alert.actions[response.action].role != .cancel else { return nil }
        return response.text
    }

    private func deleteSpace(_ space: Space, fallback: UUID) {
        if ScheduledDownloads.hasPlans {
            let queue = ScheduledDownloads.shared
            queue.replace(queue.plans.filter { $0.spaceID != space.id })
        }
        closedWindows.removeAll { $0.layout.spaces?.contains(where: { $0.spaceID == space.id }) == true }
        SpaceBoards.delete(space.id)
        for controller in windowControllers where !controller.model.isPrivate {
            controller.model.removeSpace(space.id, fallback: fallback)
        }
        withMotion(settings.settings.motion) { settings.update { $0.spaces.removeAll { $0.id == space.id } } }
        if let proxy = space.proxy { ProxyPasswords.delete(proxy.id) }
        guard space.isolatesData else { return }
        spaceProfiles[space.id] = nil
        // WebKit only deletes a store nobody uses; give the closed web views a moment to go away.
        Task { @MainActor in
            for attempt in 0..<5 {
                try? await Task.sleep(for: .milliseconds(500 * (attempt + 1)))
                if (try? await WebProfile.removeIsolatedData(spaceID: space.id)) != nil { return }
            }
        }
    }

    /// Opens a URL from a menu, the History window or another app in the frontmost regular window.
    func open(_ url: URL, newTab: Bool = false) {
        let target = frontmostRegularWindow ?? openWindow()
        if newTab { target.model.openNewTab(url: url) } else { target.model.open(url) }
        target.window?.makeKeyAndOrderFront(nil)
    }

    private func switchTo(_ info: OpenTabInfo) {
        guard let controller = windowControllers.first(where: { $0.model.id == info.windowID }) else { return }
        controller.model.select(info.tabID)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Benchmark

    private func startBenchmark(_ config: BenchmarkRunner.Config) {
        let controller = openWindow(isPrivate: true)
        controller.model.dismissCommandBar()
        guard let window = controller.window else { return }
        let runner = BenchmarkRunner(config: config, model: controller.model, window: window)
        benchmark = runner
        NSApp.activate()
        Task { await runner.run() }
    }

    // MARK: Prefetch

    /// Re-applies "Connect early" to every profile whenever the setting or system conditions change.
    /// Uses Observation, so nothing polls.
    private func observePrivacy(previous: PrivacyPreferences? = nil) {
        let prefs = withObservationTracking { settings.settings.privacy } onChange: { [weak self] in
            Task { @MainActor in self?.observePrivacy(previous: self?.lastPrivacy) }
        }
        lastPrivacy = prefs
        if previous?.clipboardAlerts != prefs.clipboardAlerts {
            ClipboardNotice.configure(enabled: prefs.clipboardAlerts) { [weak self] web, host, operation in
                let window = (web.window?.windowController as? BrowserWindowController)?.model
                let model = window ?? self?.browserWindowModels.first { owner in
                    owner.allTabs.contains { owner.liveWebView(for: $0.id) === web }
                }
                model?.privacy.clipboard(host, operation: operation)
            }
        }
        guard prefs != previous else { return }
        for model in browserWindowModels {
            if !prefs.receipts { model.privacyStorage?.clear(extensions: false) }
            if !prefs.logsExtensions { model.privacyStorage?.clear(extensions: true) }
            if prefs.protectedSites != previous?.protectedSites { model.protectionChanged() }
        }
    }

    private var lastPrivacy: PrivacyPreferences?

    private func applyPrefetchSettings() {
        let level = withObservationTracking {
            _ = systemMonitor.conditions
            return settings.settings.prefetch
        } onChange: { [weak self] in
            Task { @MainActor in self?.applyPrefetchSettings() }
        }
        systemMonitor.setNetworkMonitoring(level != .off)
        for profile in profiles { applyPrefetch(to: profile) }
        for controller in windowControllers where !PrefetchPolicy.allowsPrerender(level, systemMonitor.conditions) {
            controller.model.cancelPrerender()
        }
    }

    private func applyPrefetch(to profile: WebProfile) {
        let wanted = !profile.isDisposable && PrefetchPolicy.allowsPreconnect(settings.settings.prefetch, systemMonitor.conditions)
        guard wanted != profile.hasUserScript(named: PreconnectScript.name) else { return }
        profile.setUserScript(wanted ? PreconnectScript.make() : nil, named: PreconnectScript.name)
    }

    // MARK: Shields

    /// Installs compiled lists right away (they're memory-mapped, so this is quick) and keeps them in step
    /// with Settings. Downloads and conversion happen in a helper process, never in this one.
    private func startShields(allowUpdates: Bool) {
        shields.allowsUpdates = allowUpdates
        if allowUpdates { // not in benchmark runs
            WebProfile.standard.onBlockedRequest = { [weak self] url in self?.shieldsStats.record(url) }
        }
        shields.onRulesChanged = { [weak self] lists, genericHiding, scriptlets in
            guard let self else { return }
            self.ruleLists = lists
            self.genericHiding = genericHiding
            self.scriptlets = scriptlets
            self.rulesVersion += 1
            for profile in self.profiles { self.applyShields(to: profile) }
        }
        applyShieldsSettings()
    }

    /// Every profile in use: the shared one, each Space's own, and each private window's.
    private var profiles: [WebProfile] {
        var profiles = [WebProfile.standard] + spaceProfiles.values
        for controller in windowControllers where controller.model.isPrivate {
            profiles.append(controller.model.profile)
        }
        return profiles
    }

    private func applyShieldsSettings() {
        let current = withObservationTracking {
            settings.settings
        } onChange: { [weak self] in
            Task { @MainActor in self?.applyShieldsSettings() }
        }
        for profile in profiles { applyShields(to: profile, settings: current) }
        let wanted = FilterListCatalog.wantedGroups(current)
        Task { await shields.configure(wanted) }
    }

    private func applyShields(to profile: WebProfile, settings current: BrowserSettings? = nil) {
        let current = current ?? settings.settings
        profile.shieldsOffSites = current.shieldsOffSites
        profile.hardening = current.hardening
        profile.cleansLinks = current.cleanLinks
        profile.sendsPrivacySignal = current.globalPrivacyControl
        profile.httpsOnly = current.httpsOnly
        profile.fraudWarnings = current.fraudWarnings
        if profile.shieldsRulesVersion != rulesVersion {
            profile.setShieldsRules(ruleLists, genericHiding: genericHiding, scriptlets: scriptlets, version: rulesVersion)
        }
        let wantsScript = !genericHiding.isEmpty
        if wantsScript != profile.hasUserScript(named: ShieldsCosmeticScript.name) {
            profile.setUserScript(wantsScript ? ShieldsCosmeticScript.make() : nil, named: ShieldsCosmeticScript.name,
                                  requiresShields: true)
        }
        let wantsConsent = current.shieldsLevel != .off && current.hideCookieBanners
        if wantsConsent != profile.hasUserScript(named: ConsentRejectScript.name) {
            profile.setUserScript(wantsConsent ? ConsentRejectScript.make() : nil, named: ConsentRejectScript.name,
                                  requiresShields: true)
        }
        applyProxy(to: profile, settings: current)
    }

    // MARK: Proxy

    /// Sends a profile's pages through its proxy: a Space with its own cookies uses its own, everything else
    /// (the shared Spaces and private windows) the shared one. Runs with Shields, so before any page loads.
    /// A password comes from the Keychain off the main thread; until then the proxy is set without it, so pages
    /// wait at the proxy instead of going direct.
    private func applyProxy(to profile: WebProfile, settings current: BrowserSettings) {
        let server: ProxyServer?
        if let spaceID = spaceProfiles.first(where: { $0.value === profile })?.key {
            server = current.spaces.first { $0.id == spaceID }?.proxy
        } else {
            server = current.proxy
        }
        guard let server, server.hasPassword else {
            profile.setProxy(server, password: nil)
            return
        }
        guard profile.proxy != server else { return } // already set, with its password or about to get it
        profile.setProxy(server, password: nil)
        Task { @MainActor [weak profile] in
            let password = await ProxyPasswords.password(for: server.id)
            guard let profile, profile.proxy == server else { return }
            profile.setProxy(server, password: password)
        }
    }

    // MARK: Session

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    /// The snapshot is taken here (it reads WebKit state, which lives on the main thread); encoding and
    /// writing happen on a serial queue so a big session never hitches the window. At quit the write is
    /// synchronous, and the serial queue keeps it last.
    private func saveNow(synchronously: Bool = false) {
        guard benchmark == nil else { return }
        let windows = windowControllers.filter { !$0.model.isPrivate }.map { $0.model.snapshot() }
        guard !windows.isEmpty else { return }
        Rewind.shared.sessionSaved(windows.map(settings.settings.privacy.forRewind), spaces: settings.settings.spaces)
        let snapshot = SessionSnapshot(windows: windows)
        let file = sessionFile
        if synchronously {
            sessionQueue.sync { try? file.save(snapshot) }
        } else {
            sessionQueue.async { try? file.save(snapshot) }
        }
    }

    // MARK: Rewind

    private var rewindActions: RewindActions {
        RewindActions(
            now: { [weak self] in self?.currentMoment() },
            goBack: { [weak self] moment, model in await self?.goBack(to: moment, from: model) ?? false },
            openBeside: { [weak self] moment in
                self?.bringBackSpaces(of: moment)
                for window in moment.windows {
                    var copy = window.renamingTabs { _ in UUID() }
                    copy.id = UUID()
                    copy.frame = nil
                    self?.openWindow(snapshot: copy)
                }
            })
    }

    private var regularWindows: [BrowserWindowController] { windowControllers.filter { !$0.model.isPrivate } }

    private func currentMoment() -> RewindMoment {
        RewindMoment(date: .now, windows: regularWindows.map { settings.settings.privacy.forRewind($0.model.snapshot()) }, spaces: settings.settings.spaces)
    }

    /// A Space deleted since comes back with its name and look (one with its own website data starts signed out).
    private func bringBackSpaces(of moment: RewindMoment) {
        for space in moment.missingSpaces(existing: settings.settings.spaces) { settings.saveSpace(space) }
    }

    /// Every regular window goes back to `moment`. Returns false if you decided against it.
    private func goBack(to moment: RewindMoment, from model: BrowserWindowModel) async -> Bool {
        let front = regularWindows.sorted { a, _ in a.model === model }
        let plan = RewindWindowPlan(then: moment.windows.map(\.id), open: front.map(\.model.id))
        func controller(_ id: UUID?) -> BrowserWindowController? { front.first { $0.model.id == id } }

        var changes: [(BrowserWindowModel, WindowSnapshot?)] = []
        for (window, target) in zip(moment.windows, plan.targets) {
            if let target = controller(target) { changes.append((target.model, window)) }
        }
        for id in plan.closing {
            if let closing = controller(id) { changes.append((closing.model, nil)) }
        }

        // Recheck after waiting on a prompt. A new tab, navigation or keystroke invalidates the plan.
        func displaced() -> [(BrowserWindowModel, BrowserTab)] {
            changes.flatMap { owner, window in owner.displacedTabs(by: window).map { (owner, $0) } }
        }
        let tabs = displaced()
        let urls = tabs.map { $0.1.url }
        var approvedBusy = false
        while true {
            let input = RewindInputCheck()
            defer { input.stop() }
            var busy = 0
            for (owner, tab) in tabs {
                if await owner.mayLoseInput(tab) {
                    let alert = WispAlert("Keep your work open",
                        message: "A tab may have unsaved changes. Open the earlier tabs in new windows and leave your current windows untouched.",
                        actions: [.init("Cancel", role: .cancel), .init("Open beside")])
                    if await WispAlertCenter.run(alert, in: model.hostWindow).action == 1 {
                        rewindActions.openBeside(moment)
                    }
                    return false
                }
                if !approvedBusy, await owner.isBusy(tab.id) { busy += 1 }
            }
            guard !input.changed,
                  Set(regularWindows.map(\.model.id)) == Set(front.map(\.model.id)),
                  displaced().map({ $0.1.id }) == tabs.map({ $0.1.id }), urls == tabs.map({ $0.1.url }) else {
                model.showPageToolNote("Your tabs changed. Try Rewind again.")
                return false
            }
            input.stop()
            guard busy > 0 else { break }
            let alert = WispAlert(busy == 1 ? "A tab is busy" : "\(busy) tabs are busy",
                                  message: "Going back may interrupt playback or a call.",
                                  actions: [.init("Cancel", role: .cancel), .init("Go back anyway", role: .destructive)])
            guard await WispAlertCenter.run(alert, in: model.hostWindow).action == 1 else { return false }
            approvedBusy = true
        }

        bringBackSpaces(of: moment)
        for (window, target) in zip(moment.windows, plan.targets) {
            if let target = controller(target) {
                target.model.goBack(to: window)
            } else {
                var copy = window.renamingTabs { _ in UUID() }
                copy.id = regularWindows.contains { $0.model.id == window.id } ? UUID() : window.id
                openWindow(snapshot: copy)
            }
        }
        for id in plan.closing { controller(id)?.close() }
        model.hostWindow?.makeKeyAndOrderFront(nil)
        return true
    }

    // MARK: Control-Tab

    /// A two-finger sideways swipe over the sidebar switches Spaces (over the page, it's left to the page,
    /// which uses it for back and forward).
    private func installScrollMonitor() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let consumed = MainActor.assumeIsolated { self?.handleScroll(event) ?? false }
            return consumed ? nil : event
        }
    }

    private func handleScroll(_ event: NSEvent) -> Bool {
        guard event.momentumPhase.isEmpty, !event.phase.isEmpty,
              let controller = event.window?.windowController as? BrowserWindowController else { return false }
        let model = controller.model
        let phase: SpaceSwipeTracker.Phase
        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            // Only start tracking over the sidebar, in a window with more than one Space.
            let width = event.window?.contentView?.bounds.width ?? 0
            isTrackingSpaceSwipe = model.spaces.count > 1
                && model.sidebarContains(event.locationInWindow, windowWidth: width)
            guard isTrackingSpaceSwipe else { return false }
            phase = .began
        } else if !isTrackingSpaceSwipe {
            return false
        } else if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            phase = .ended
            isTrackingSpaceSwipe = false
        } else {
            phase = .changed
        }
        // Natural scrolling reports deltas in the content's direction, which is the fingers' direction.
        let sign: Double = event.isDirectionInvertedFromDevice ? 1 : -1
        let result = spaceSwipe.handle(phase, fingerDX: sign * event.scrollingDeltaX, fingerDY: sign * event.scrollingDeltaY)
        if let offset = result.offset { model.switchSpace(offset: offset) }
        return result.consume
    }

    /// In split view, clicking a pane focuses it. The web view swallows clicks before SwiftUI sees them, so
    /// this watches mouse-downs and lets them through untouched.
    private func installClickMonitor() {
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            MainActor.assumeIsolated {
                guard let contentView = event.window?.contentView,
                      event.window?.windowController is BrowserWindowController else { return }
                // hitTest takes a point in the superview's coordinates.
                let point = contentView.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
                var view = contentView.hitTest(point)
                while let current = view, !(current is WebContainerView) { view = current.superview }
                (view as? WebContainerView)?.onActivate?()
            }
            return event
        }
    }

    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let type = event.type
            let keyCode = event.keyCode
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let consumed = MainActor.assumeIsolated {
                if type == .keyDown, let bridge = self?.extensionBridge, bridge.handleKeyDown(event) { return true }
                return self?.handleKey(type: type, keyCode: keyCode, flags: flags) ?? false
            }
            return consumed ? nil : event
        }
    }

    private func handleKey(type: NSEvent.EventType, keyCode: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        guard let model = keyWindowController?.model else { return false }
        if let window = model.hostWindow, WispSheetState.isPresent(in: window) { return false }
        let tabKey: UInt16 = 48
        let escapeKey: UInt16 = 53
        switch type {
        case .keyDown where keyCode == tabKey && flags.contains(.control) && !flags.contains(.command):
            model.controlTabPressed(backward: flags.contains(.shift))
            return true
        case .keyDown where keyCode == escapeKey && model.isSwitching:
            model.cancelSwitcher()
            return true
        case .keyDown where keyCode == escapeKey && flags.isDisjoint(with: [.command, .option, .control, .shift]):
            return model.handleEscape()
        case .keyDown where keyCode == 36 && model.peekTab != nil
            && flags.intersection([.command, .option, .control, .shift]) == .command:
            // ⌘↩ keeps the Peek as a tab.
            model.openPeekAsTab()
            return true
        case .flagsChanged where !flags.contains(.control) && model.isSwitching:
            model.commitSwitcher()
            return false
        default:
            return false
        }
    }

    // MARK: App-level menu actions (used when no browser window is key)

    @objc func newWindow(_ sender: Any?) { openWindow() }
    @objc func newTemporaryIdentity(_ sender: Any?) { openWindow(isPrivate: true, disposable: true) }
    @objc func newPrivateWindow(_ sender: Any?) { openWindow(isPrivate: true) }

    @objc func newTab(_ sender: Any?) {
        if let model = keyWindowController?.model {
            model.presentCommandBar(.newTab)
        } else {
            openWindow()
        }
    }

    /// Close Tab's key (⌘W in every set) closes other windows (setup, a mini window), as it does in any Mac app.
    /// Browser windows handle `closeTab` themselves first (closing an open Settings or History page before a tab).
    @objc func closeTab(_ sender: Any?) {
        NSApp.keyWindow?.performClose(sender)
    }

    @objc func showSettings(_ sender: Any?) {
        showSettings(pane: nil)
    }

    @objc func showAbout(_ sender: Any?) {
        showAppPage(.about)
    }

    func showSettings(pane: SettingsPane?) {
        showAppPage(.settings, pane: pane)
    }

    /// Settings, History, Activity Monitor and About open as a page in the browser window you're using (a new
    /// window if there's none). See `AppPage`.
    private func showAppPage(_ page: AppPage, pane: SettingsPane? = nil, tool: SettingsTool? = nil) {
        let window = keyWindowController ?? frontmostRegularWindow ?? openWindow()
        window.model.showAppPage(page, pane: pane, tool: tool)
        window.showWindow(nil)
        window.window?.makeKeyAndOrderFront(nil)
    }

    private var appPageServices: AppPageServices {
        AppPageServices(
            settings: { [unowned self] in self.settingsContext },
            history: { [unowned self] in
                HistoryPageContext(library: self.library, settings: self.settings,
                                   clear: { [weak self] in self?.clearHistory(nil) })
            },
            activity: { [unowned self] in self.activityMonitorModel() },
            activityShown: { [weak self] in
                guard let self else { return }
                self.activityViewers += 1
                if self.activityViewers == 1 { self.activityMonitorModel().start() }
            },
            activityHidden: { [weak self] in
                guard let self else { return }
                self.activityViewers = max(self.activityViewers - 1, 0)
                if self.activityViewers == 0 { self.activityModel?.stop() }
            },
            cleaner: { [unowned self] in self.cleanerModel() },
            rewind: { [unowned self] in self.rewindActions })
    }

    // MARK: Setup

    /// The welcome screen on first launch, or setup again from Settings.
    func showOnboarding(isRerun: Bool) {
        if let existing = onboardingWindowController {
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        let model = OnboardingModel(settings: settings, importer: importer, isRerun: isRerun,
                                    passwords: { [unowned self] in self.passwords },
                                    deleteSpace: { [weak self] space in self?.confirmDelete(space, from: nil) }) { [weak self] skipped in
            self?.finishOnboarding(skippedSetup: skipped, isRerun: isRerun)
        }
        let playsIntro = !isRerun && settings.settings.motion.allowsAmbientMotion
            && UserDefaults.standard.object(forKey: "WispSkipIntro") == nil
        let pointer = NSEvent.mouseLocation
        let screen = playsIntro
            ? NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? NSScreen.main
            : nil
        let controller = OnboardingWindowController(model: model, introScreen: screen)
        onboardingWindowController = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    /// Runs once however setup ends (a button, or closing its window).
    private func finishOnboarding(skippedSetup: Bool, isRerun: Bool) {
        guard let controller = onboardingWindowController else { return }
        controller.finish { [weak self] cloud in
            self?.revealBrowser(skippedSetup: skippedSetup, isRerun: isRerun, under: cloud)
        }
    }

    private func revealBrowser(skippedSetup: Bool, isRerun: Bool, under cloud: CloudReveal?) {
        onboardingWindowController = nil
        if !isRerun {
            settings.update {
                $0.hasCompletedSetup = true
                // Skipped setup: offer the two steps that matter most (import, default browser) once, later.
                if skippedSetup { $0.showsSetupTip = true }
            }
            UserDefaults.standard.removeObject(forKey: "WispShowOnboarding")
            // Covers the tour, Start browsing, closing setup and motion-off launches.
            Task { await FirstRunFilm.shared.discard() }
        }
        if !windowControllers.contains(where: { !$0.model.isPrivate }) { restoreSessionOrOpenWindow(under: cloud) }
        frontmostRegularWindow?.window?.makeKeyAndOrderFront(nil)
        // Proton VPN picked in setup: install it now that setup is over.
        if settings.settings.isEnabled(.vpn) { loadedVPN?.installIfMissing() }
    }

    /// Light, dark or automatic, kept in step with the setting.
    private func observeAppearance() {
        AppearanceApplier.apply(settings.settings.appearance)
        withObservationTracking {
            _ = settings.settings.appearance
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeAppearance() }
        }
    }

    // MARK: Downloads

    func configureSchedule() {
        let queue = ScheduledDownloads.shared
        queue.profile = { [weak self] plan in
            guard let self, !isPanicking, let space = settings.settings.spaces.first(where: { $0.id == plan.spaceID }),
                  plan.ready(in: space, unlocked: !space.isLocked || !AppLock.shared.isLocked(.space(space.id))) else { return nil }
            return profile(for: space)
        }
        queue.schedule()
    }

    /// Reads the saved downloads list and keeps it in step with Settings ▸ General.
    private func startDownloadsList() {
        let manager = DownloadManager.shared
        manager.configure(file: DownloadsFile(url: Brand.applicationSupportURL.appendingPathComponent("downloads.json")),
                          retention: settings.settings.downloadsRetention)
        manager.retry = { [weak self] url, isPrivate in
            guard let self else { return }
            let window = isPrivate
                ? windowControllers.last { $0.model.isPrivate }
                : frontmostRegularWindow ?? openWindow()
            window?.model.startDownload(url)
        }
        manager.onFinish = { [weak self] item in self?.nameDownloadAutomatically(item) }
        observeDownloadsRetention()
    }

    /// Download names set to automatic: a file named like "3f9a7c21.pdf" gets a readable name as soon as it
    /// finishes. The list shows Undo.
    private func nameDownloadAutomatically(_ item: DownloadItem) {
        guard item.allowsNaming(settings.settings.privacy), settings.settings.assistantMode(.downloadNames) == .automatic,
              DownloadNaming.looksMachineMade(item.filename),
              FileManager.default.fileExists(atPath: item.destination.path),
              AssistantAvailability.status.isAvailable else { return }
        let original = item.filename
        Task {
            guard let name = try? await DownloadNamer.suggestion(for: original, pageTitle: item.pageTitle,
                                                                 host: item.sourceURL?.host()),
                  item.filename == original else { return }
            DownloadManager.shared.rename(item, to: name, undoable: true)
        }
    }

    /// Tab names moved off "automatically": automatic names leave every window's tabs.
    private func observeAssistantModes() {
        let tabNames = withObservationTracking { settings.settings.assistantMode(.tabNames) } onChange: { [weak self] in
            Task { @MainActor in self?.observeAssistantModes() }
        }
        guard tabNames != .automatic else { return }
        for controller in windowControllers { controller.model.clearAutomaticTabNames() }
    }

    private func observeDownloadsRetention() {
        let retention = withObservationTracking { settings.settings.downloadsRetention } onChange: { [weak self] in
            Task { @MainActor in self?.observeDownloadsRetention() }
        }
        DownloadManager.shared.setRetention(retention)
    }

    // MARK: Memory budget and battery saver

    private var appliedBudget: MemoryBudget?
    private var appliedBatterySaver: Bool?
    private var appliedSpaceLimits: [UUID: UInt64] = [:]

    /// A new budget is checked at once (not on the next minute's pass); battery saver follows the setting.
    private func observePerformanceSettings() {
        let (preferences, conditions, charge) = withObservationTracking {
            (settings.settings, systemMonitor.conditions, systemMonitor.charge)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePerformanceSettings() }
        }
        let budget = preferences.memoryBudget
        let conserve = PerformancePolicy.conserve(enabled: preferences.automaticLightweight, onBattery: conditions.onBattery,
                                                  charge: charge, lowPower: conditions.lowPowerMode)
        let changed = conserve != performance.lightweight
        if changed {
            performance.lightweight = conserve
            systemMonitor.setConserving(conserve)
            if conserve { Task { await tabSleep.runPass() } }
        }
        let batterySaver = preferences.batterySaver || conserve
        let limits = Dictionary(preferences.spaces.compactMap { space in
            space.memoryBudget.bytes.map { (space.id, $0) }
        }, uniquingKeysWith: min)
        let historyChanged = performance.keepsHistory != preferences.performanceHistory
        if historyChanged { performance.keepsHistory = preferences.performanceHistory }
        if budget != appliedBudget || limits != appliedSpaceLimits || historyChanged {
            appliedSpaceLimits = limits
            // At launch, wait for the restored pages to start, or the first reading misses them until the
            // next minute's pass.
            let atLaunch = appliedBudget == nil
            appliedBudget = budget
            Task {
                if atLaunch, budget != .off || !limits.isEmpty || preferences.performanceHistory { try? await Task.sleep(for: .seconds(8)) }
                await tabSleep.runBudgetPass()
            }
        }
        if changed || batterySaver != appliedBatterySaver {
            appliedBatterySaver = batterySaver
            applyBatterySaver()
        }
    }

    /// Holds autoplay while battery saver is on and the Mac is unplugged.
    private func applyBatterySaver() {
        AutoplayHold.apply(performance.lightweight || (settings.settings.batterySaver && systemMonitor.conditions.onBattery))
    }

    // MARK: Shortcuts

    private var appliedShortcuts: ShortcutMap?

    /// Keeps the menu bar's keys in step with Settings ▸ Shortcuts.
    private func observeShortcuts() {
        let map = withObservationTracking { settings.shortcuts } onChange: { [weak self] in
            Task { @MainActor in self?.observeShortcuts() }
        }
        guard map != appliedShortcuts else { return }
        appliedShortcuts = map
        MainMenu.applyShortcuts(map)
    }

    // MARK: Page tools

    /// What `observePageFeatures` last applied, so unrelated settings changes do nothing.
    private struct PageFeatureState: Equatable {
        var disabled: Set<BrowserFeature>
        var darkPages: DarkPagesMode
        var darkOffSites: Set<String>
        var clipboardHistory: Bool
        var focusBlocksSites: Bool
        var focusSites: [String]
        var siteLimits: [SiteTimeLimit]
    }
    private var appliedPageFeatures: PageFeatureState?
    /// Whether new pages currently get dark mode's engine (see `darkEngineNeeded`).
    private var darkEngineInstalled = false
    /// Watches Wisp's appearance while dark mode is "When my Mac is in dark mode".
    private var darkPagesAppearanceObservation: NSKeyValueObservation?

    /// Keeps dark mode's page script, the menus and every window in step with Settings ▸ Tools.
    /// Dark mode's engine is only read from disk when it's first turned on.
    private func observePageFeatures() {
        let current = withObservationTracking {
            let settings = settings.settings
            return PageFeatureState(disabled: settings.offFeatures, darkPages: settings.darkPages,
                                    darkOffSites: settings.darkPagesOffSites, clipboardHistory: settings.clipboardHistory,
                                    focusBlocksSites: settings.focusBlocksSites, focusSites: settings.focusSites,
                                    siteLimits: settings.siteLimits)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePageFeatures() }
        }
        guard current != appliedPageFeatures else { return }
        let previous = appliedPageFeatures
        appliedPageFeatures = current
        let mode = current.disabled.contains(.darkMode) ? .off : current.darkPages
        let previousMode = previous.map { $0.disabled.contains(.darkMode) ? .off : $0.darkPages } ?? .off
        if mode != previousMode || current.darkOffSites != previous?.darkOffSites {
            installDarkModeScript(mode: mode, offSites: current.darkOffSites)
            // Pages already open change now, not on their next load (skipped at launch: nothing is open).
            if previous != nil { updateOpenPagesForDarkMode(mode, offSites: current.darkOffSites) }
        }
        let mediaOn = !current.disabled.contains(.media)
        if mediaOn != (previous.map { !$0.disabled.contains(.media) } ?? false) {
            // Each tab's own volume: a small script, idle in every page until a tab is turned down.
            WebProfile.setFeatureScript(mediaOn ? TabVolume.userScript() : nil, named: TabVolume.scriptName)
        }
        let passwordsOn = !current.disabled.contains(.passwords)
        if passwordsOn != (previous.map { !$0.disabled.contains(.passwords) } ?? false) {
            applyPasswordAutofill(passwordsOn)
        }
        applyPowerTools(current, previous: previous)
        MainMenu.applyFeatures(settings.settings, to: NSApp.mainMenu)
        if let previous, current.disabled != previous.disabled {
            let turnedOn = previous.disabled.subtracting(current.disabled)
            windowControllers.forEach { $0.model.featuresDidChange(turnedOn: turnedOn) }
        }
    }

    /// Whether new pages need dark mode's 360 KB engine: always for On; for "When my Mac is in dark mode" only while
    /// Wisp looks dark. Why: pages opened in light mode would otherwise each parse and keep an engine they don't use.
    private func darkEngineNeeded(_ mode: DarkPagesMode) -> Bool {
        switch mode {
        case .off: false
        case .always: true
        case .withSystem: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private func installDarkModeScript(mode: DarkPagesMode, offSites: Set<String>) {
        darkEngineInstalled = darkEngineNeeded(mode)
        WebProfile.setFeatureScript(darkEngineInstalled ? DarkModeScript.userScript(mode: mode, offSites: offSites) : nil,
                                    named: DarkModeScript.scriptName)
        if mode != .withSystem {
            darkPagesAppearanceObservation = nil
        } else if darkPagesAppearanceObservation == nil {
            darkPagesAppearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
                Task { @MainActor in self?.appearanceChangedForDarkPages() }
            }
        }
    }

    /// Wisp turned dark or light while dark mode follows the Mac. Turning dark, open pages get the engine now
    /// (pages that already have it switch by themselves through `prefers-color-scheme`).
    private func appearanceChangedForDarkPages() {
        guard let state = appliedPageFeatures else { return }
        let mode = state.disabled.contains(.darkMode) ? .off : state.darkPages
        guard mode == .withSystem, darkEngineNeeded(mode) != darkEngineInstalled else { return }
        installDarkModeScript(mode: mode, offSites: state.darkOffSites)
        if darkEngineInstalled { updateOpenPagesForDarkMode(mode, offSites: state.darkOffSites) }
    }

    /// Open pages follow the settings now. Without the engine in use (dark mode following a light Mac), only
    /// pages that already have it are updated, so the rest don't load it for nothing.
    private func updateOpenPagesForDarkMode(_ mode: DarkPagesMode, offSites: Set<String>) {
        let loadsEngine = darkEngineInstalled
        for model in windowControllers.map(\.model) {
            for tab in model.allTabs {
                guard let webView = model.liveWebView(for: tab.id) else { continue }
                Task { await DarkModeScript.update(webView, mode: mode, offSites: offSites, loadsEngine: loadsEngine) }
            }
        }
    }

    /// Boosts' page script, clipboard history and focus blocking, in step with Settings.
    private func applyPowerTools(_ current: PageFeatureState, previous: PageFeatureState?) {
        let boostsOn = !current.disabled.contains(.boosts)
        if boostsOn != (previous.map { !$0.disabled.contains(.boosts) } ?? false) {
            powerTools.applyBoosts(boostsOn)
        }
        powerTools.applyClipboard(!current.disabled.contains(.notes) && current.clipboardHistory)
        powerTools.applyStudy(disabled: current.disabled)
        applyMiniPlayer(!current.disabled.contains(.miniPlayer))
        applyVPN(!current.disabled.contains(.vpn))
        // Picked just now in the Mods store or Settings: install Proton VPN if it isn't here. During setup this
        // waits for setup to end (`finishOnboarding`).
        if let previous, previous.disabled.contains(.vpn), !current.disabled.contains(.vpn), onboardingWindowController == nil {
            loadedVPN?.installIfMissing()
        }
        if current.disabled.contains(.pageWatch) {
            loadedPageWatches?.stop()
        } else if loadedPageWatches != nil
                    || FileManager.default.fileExists(atPath: PageWatchStore.defaultFileURL.path) {
            pageWatches.start()
        }
        if current.disabled.contains(.focus) {
            if powerTools.isFocusing { powerTools.endFocus() }
            if powerTools.siteTime != nil { powerTools.applySiteLimits() }
        } else if current.focusBlocksSites != previous?.focusBlocksSites || current.focusSites != previous?.focusSites
                    || current.siteLimits != previous?.siteLimits
                    || previous.map({ $0.disabled.contains(.focus) }) != false {
            powerTools.applySiteLimits()
        }
    }

    /// Starts or stops the Spotify mini player and hands it to every window.
    private func applyMiniPlayer(_ on: Bool) {
        guard on != (loadedMiniPlayer != nil) else { return }
        if on {
            let player = SpotifyPlayer()
            player.revealWebPlayer = { [weak self] webView in self?.reveal(webView) }
            // The Spotify button opens Spotify's web player in the side panel, never the Spotify app.
            player.openWebPlayer = { [weak self] song in
                guard let controller = self?.frontmostRegularWindow else { return false }
                controller.model.toggleSpotifyPanel(at: song)
                controller.window?.makeKeyAndOrderFront(nil)
                return true
            }
            player.start()
            loadedMiniPlayer = player
            // Spotify's web player in a tab: a small script that only runs on open.spotify.com.
            WebProfile.setFeatureScript(SpotifyWebBridge.userScript(), named: SpotifyWebBridge.scriptName)
            WebProfile.setFeatureMessageHandler(SpotifyWebBridge(player: player), named: SpotifyWebBridge.handlerName,
                                                in: SpotifyWebBridge.world)
        } else {
            loadedMiniPlayer?.stop()
            loadedMiniPlayer = nil
            WebProfile.setFeatureScript(nil, named: SpotifyWebBridge.scriptName)
            WebProfile.setFeatureMessageHandler(nil, named: SpotifyWebBridge.handlerName, in: SpotifyWebBridge.world)
        }
        windowControllers.forEach { $0.model.miniPlayer = loadedMiniPlayer }
    }

    /// Starts or stops Proton VPN's status and switch and hands it to every window. Turning the feature off leaves
    /// the VPN itself as it is.
    private func applyVPN(_ on: Bool) {
        guard on != (loadedVPN != nil) else { return }
        if on {
            let vpn = ProtonVPN()
            vpn.announces = { [weak self] in self?.settings.settings.vpn.showsConnectionCard ?? true }
            vpn.showNote = { [weak self] text in self?.keyWindowController?.model.showPageToolNote(text) }
            vpn.start()
            loadedVPN = vpn
        } else {
            loadedVPN?.stop()
            loadedVPN = nil
        }
        windowControllers.forEach { $0.model.vpn = loadedVPN }
    }

    // MARK: Mods

    /// Keeps mods in step with Settings and the Mods menu. Nothing is made until a mod is on; after the last one is
    /// turned off (or the feature is), everything is undone and the controller is dropped.
    private func observeMods() {
        let (mods, featureOn) = withObservationTracking {
            (settings.settings.mods, settings.settings.isEnabled(.mods))
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeMods() }
        }
        if let appliedMods, appliedMods.settings == mods, appliedMods.featureOn == featureOn { return }
        appliedMods = (mods, featureOn)
        let wanted = featureOn && mods.hasAnyOn
        guard wanted || loadedMods != nil else { return }
        let controller = loadedMods ?? ModsController { [weak self] in
            guard let self else { return [] }
            return self.windowControllers.flatMap { controller in
                controller.model.allTabs.compactMap { controller.model.liveWebView(for: $0.id) }
            }
        }
        controller.apply(mods, featureOn: featureOn)
        loadedMods = wanted ? controller : nil
    }

    /// Mods ▸ a mod: turns it on or off (a filter or sound replaces the one of its kind that was on).
    @objc func toggleMod(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        settings.update { $0.mods.toggle(id) }
    }

    @objc func turnOffAllMods(_ sender: Any?) {
        settings.update { $0.mods.turnAllOff() }
    }

    /// Mods ▸ Browse Mods…: the store, in the window in front.
    @objc func showModsStore(_ sender: Any?) {
        showAppPage(.mods)
    }

    @objc func showModsSettings(_ sender: Any?) {
        showAppPage(.settings, pane: .tools, tool: .feature(.mods))
    }

    /// Brings the window and tab holding this web view to the front (the mini player's cover, for the web player).
    private func reveal(_ webView: WKWebView) {
        for controller in windowControllers {
            let model = controller.model
            if model.revealSideApp(webView) {
                controller.window?.makeKeyAndOrderFront(nil)
                return
            }
            guard let tab = model.allTabs.first(where: { model.liveWebView(for: $0.id) === webView }) else { continue }
            model.select(tab.id)
            controller.window?.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
    }

    /// Puts the sign-in field script and its message handler in every web view, or takes them out. Both are
    /// tiny; the password manager isn't made until a page reports a sign-in field. Pages already open pick
    /// the script up on their next load.
    private func applyPasswordAutofill(_ on: Bool) {
        if on {
            WebProfile.setFeatureScript(PasswordAutofillScript.userScript(), named: PasswordAutofillScript.scriptName)
            let handler = AutofillMessageHandler { [weak self] event, webView, url in
                self?.passwords.handle(event, in: webView, url: url) ?? false
            }
            WebProfile.setFeatureMessageHandler(handler, named: PasswordAutofillScript.handlerName,
                                                in: PasswordAutofillScript.world)
        } else {
            WebProfile.setFeatureScript(nil, named: PasswordAutofillScript.scriptName)
            WebProfile.setFeatureMessageHandler(nil, named: PasswordAutofillScript.handlerName,
                                                in: PasswordAutofillScript.world)
            loadedPasswords?.close()
        }
    }

    @objc func showPasswords(_ sender: Any?) {
        showSettings(pane: .passwords)
    }

    @objc func showActivityMonitor(_ sender: Any?) {
        showAppPage(.activity)
    }

    private func activityMonitorModel() -> ActivityMonitorModel {
        if let activityModel { return activityModel }
        let model = ActivityMonitorModel(
            performance: performance,
            tabs: { [weak self] in self?.activityTabs() ?? [] },
            show: { [weak self] tab in
                self?.switchTo(OpenTabInfo(windowID: tab.windowID, tabID: tab.id, title: tab.title, url: nil))
            },
            sleep: { [weak self] tab in
                _ = await self?.windowControllers.first { $0.model.id == tab.windowID }?.model.sleepTab(tab.id, force: true)
            },
            close: { [weak self] tab in
                self?.windowControllers.first { $0.model.id == tab.windowID }?.model.close(tab.id)
            },
            sleepBackgroundTabs: { [weak self] in
                for model in self?.windowControllers.map(\.model) ?? [] {
                    for candidate in model.sleepCandidates() where !candidate.isSelected {
                        await model.sleepTab(candidate.id)
                    }
                }
            })
        activityModel = model
        return model
    }

    /// Every tab in every window, with the process its page runs in (when WebKit says).
    private func activityTabs() -> [ActivityTab] {
        windowControllers.flatMap { controller in
            let model = controller.model
            return model.allTabs.map { tab in
                let webView = model.liveWebView(for: tab.id)
                return ActivityTab(id: tab.id, windowID: model.id, title: tab.title, host: tab.url?.host(),
                                   isPrivate: model.isPrivate, isAsleep: tab.isSleeping, isAudible: tab.isAudible,
                                   pid: webView?.wispWebProcessID,
                                   isVisible: model.isVisible(tab.id) || model.videoWindowTabID == tab.id,
                                   hasPage: webView != nil)
            }
        }
    }

    @objc func showHistory(_ sender: Any?) {
        showAppPage(.history)
    }

    @objc func showCleaner(_ sender: Any?) {
        showAppPage(.cleaner)
    }

    /// Window ▸ Panic Button: every window hides its tabs behind a calm page, or brings them back.
    @objc func togglePanic(_ sender: Any?) {
        let models = windowControllers.map(\.model)
        if isPanicking {
            for model in models { model.endPanic() }
        } else {
            for model in models { model.beginPanic(page: settings.settings.panic.page) }
        }
    }

    /// Window ▸ Lock Now: locked Spaces and private windows lock at once.
    @objc func lockNow(_ sender: Any?) { AppLock.shared.lockAll() }

    private var isPanicking: Bool { windowControllers.contains { $0.model.panicCover != nil } }

    private func cleanerModel() -> CleanerModel {
        if let loadedCleaner { return loadedCleaner }
        let model = CleanerModel(
            settings: settings, library: library,
            stores: { [weak self] in self?.websiteDataStores() ?? [WebProfile.standard.dataStore] },
            favorites: { [weak self] in self?.library.favorites.map(\.url) ?? [] })
        loadedCleaner = model
        return model
    }

    /// Every data store Wisp keeps on disk: the shared one and each Space's own (private windows keep nothing).
    private func startForgettingSites() {
        SiteForgetter.shared.start(.init(
            settings: settings, library: library,
            stores: { [weak self] in self?.websiteDataStores() ?? [] },
            openURLs: { [weak self] in
                guard let self else { return [] }
                let windows = windowControllers.map(\.model).filter { !$0.isPrivate }
                let tabs = windows.flatMap(\.allTabs) + windows.flatMap { $0.sideApps?.pages.values.map { $0 } ?? [] }
                return (tabs.compactMap(\.url) + miniWindows.compactMap(\.controller.tab.url))
            },
            forgetClosedTabs: { [weak self] sites in
                self?.closedWindows.removeAll()
                for controller in self?.windowControllers ?? [] { controller.model.forgetClosedTabs(onSites: sites) }
            }))
    }

    private func websiteDataStores() -> [WKWebsiteDataStore] {
        [WebProfile.standard.dataStore] + settings.settings.spaces.filter(\.isolatesData).map { profile(for: $0).dataStore }
    }

    @objc func clearHistory(_ sender: Any?) {
        ClearHistoryPrompt.run(library: library, window: NSApp.keyWindow, cleansSoul: settings.settings.cleanup.cleansSoul)
    }

    @objc func setTabLayout(_ sender: NSMenuItem) {
        guard TabLayout.allCases.indices.contains(sender.tag) else { return }
        let layout = TabLayout.allCases[sender.tag]
        withMotion(settings.settings.motion) { settings.update { $0.layout = layout } }
    }

    @objc func toggleLightweightMode(_ sender: Any?) {
        settings.update { $0.lightweightMode.toggle() }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(restoreWindow(_:)): return !closedWindows.isEmpty && !isPanicking
        case #selector(setTabLayout(_:)):
            let layout = TabLayout.allCases.indices.contains(menuItem.tag) ? TabLayout.allCases[menuItem.tag] : nil
            menuItem.state = layout == settings.settings.layout ? .on : .off
        case #selector(toggleLightweightMode(_:)):
            menuItem.state = settings.settings.lightweightMode ? .on : .off
        case #selector(toggleMod(_:)):
            menuItem.state = (menuItem.representedObject as? String).map(settings.settings.mods.isOn) == true ? .on : .off
        case #selector(turnOffAllMods(_:)):
            return settings.settings.mods.hasAnyOn
        case #selector(lockNow(_:)):
            menuItem.isHidden = !settings.settings.lock.lockPrivateWindows && !settings.settings.spaces.contains(where: \.isLocked)
            return !menuItem.isHidden
        case #selector(togglePanic(_:)):
            menuItem.title = isPanicking ? "End Panic" : "Panic Button"
        case #selector(closeTab(_:)):
            return NSApp.keyWindow != nil
        default:
            break
        }
        return true
    }
}
