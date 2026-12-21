import AppKit
import ImageIO
import BrowserCore
import DesignSystem
import Extensions
import MediaControls
import MiniPlayer
import Observation
import PageTranslation
import Reader
import Shields
import WebEngine
import WebKit

/// Whether the command bar opens a new tab or navigates the current one.
enum CommandBarMode: Equatable {
    case newTab
    case currentTab
}

@MainActor
@Observable
final class CommandBarModel {
    var isPresented = false
    /// What the user actually typed.
    var text = ""
    /// Inline autocomplete shown selected after `text` (e.g. "hub.com" after "git").
    var completion: String?
    var mode: CommandBarMode = .newTab
    var selectedIndex = 0
    /// Async results for the current text.
    var history: [HistoryEntry] = []
    var searchSuggestions: [String] = []
    /// Pages you read whose words match ("Where did I read that?").
    var pageMatches: [PageTextMatch] = []
    /// Bumped when currency rates arrive, so a currency answer is worked out again.
    var answersRevision = 0
    /// "Ask in the bar": an answer shows under the field, and what's typed next is a follow-up.
    var isAnswering = false

    /// Typed text plus any accepted-looking completion: what Return will open.
    var effectiveText: String { text + (completion ?? "") }
}

@MainActor
@Observable
final class FindModel {
    var isPresented = false
    var query = ""
    var notFound = false
}

/// Everything one browser window shows and does. Views read it; menus and the key monitor call into it.
///
/// A regular window keeps one `TabStore` per Space and shows one Space at a time; `store` and `profile`
/// always mean the current Space's. Tabs in other Spaces keep their web views until tab sleep frees them.
/// Private windows have no Spaces: one store and their own in-memory profile.
@MainActor
@Observable
final class BrowserWindowModel {
    let id: UUID
    let settings: SettingsStore
    let library: Library
    let commandBar = CommandBarModel()
    let find = FindModel()
    var isZen = false
    var isSidebarVisible = true
    /// The sidebar's width while its edge is being dragged; saved to settings when the drag ends, so a drag
    /// doesn't write settings on every frame. Nil otherwise.
    var sidebarLiveWidth: Double?
    /// How wide the sidebar is right now: the one being dragged, or the saved one.
    var sidebarWidth: Double { sidebarLiveWidth ?? sidebarReadingWidth ?? settings.settings.sidebarWidth }
    var sidebarReadingWidth: Double?
    private(set) var switcher: TabSwitcherState?
    private(set) var showsSwitcherOverlay = false
    /// The tab being dragged in the sidebar or tab bar, for live reordering.
    private(set) var draggingTabID: UUID?
    /// The favorite being dragged inside the favorites grid.
    private(set) var draggingFavoriteID: Int64?
    /// The tab folder being dragged in the sidebar, for live reordering.
    private(set) var draggingFolderID: UUID?
    /// The folder a dragged tab is over, highlighted to show that dropping adds it there.
    var folderDropTargetID: UUID?
    /// The folder whose name is being edited in place.
    var renamingFolderID: UUID?

    /// The Space this window shows. Private windows use `Space.home.id` as a stand-in.
    private(set) var spaceID: UUID
    /// Tabs per Space. A store is created the first time its Space is shown.
    private var stores: [UUID: TabStore] = [:]
    /// +1 when the last Space switch went right (to a later Space), -1 when it went left. Drives the slide.
    private(set) var spaceSwitchDirection = 1
    /// The Space being created or edited in the Space sheet.
    var spaceEditor: SpaceEditorState?
    /// Which half of the page a dragged tab is over (split view preview).
    var splitDropSide: SplitSide?
    /// The page shown in Peek (a floating preview over the window), if any.
    private(set) var peekTab: BrowserTab?
    @ObservationIgnored private var peekController: TabWebController?
    /// The tab whose page is in Wisp's video window (its card shows a note instead), and that window.
    var videoWindowTabID: UUID?
    @ObservationIgnored var videoWindow: VideoWindowController?
    /// The tab overview grid (⇧⌘\) and its thumbnails, which exist only while it's open.
    private(set) var showsOverview = false
    private(set) var overviewThumbnails: [UUID: NSImage] = [:]
    var overviewQuery = ""
    /// Shared by all windows; set by AppController (nil in private windows, which don't archive).
    @ObservationIgnored var tabArchiveProvider: (() -> TabArchiveStore?)?
    var tabArchive: TabArchiveStore? { tabArchiveProvider?() }

    /// Whether a point in the window (AppKit coordinates) is over the sidebar, for the Space swipe. Worked
    /// out from the layout rather than measured, so it can't go stale when the layout changes.
    func sidebarContains(_ point: CGPoint, windowWidth: CGFloat) -> Bool {
        let layout = settings.settings.layout
        guard isSidebarVisible, !isZen, layout.isSidebar else { return false }
        let width = shownSidebarWidth
        return layout == .sidebarLeft ? point.x <= width : point.x >= windowWidth - width
    }
    /// Set for private windows: every tab uses it.
    @ObservationIgnored private let privateProfile: WebProfile?
    /// The profile for a Space (the shared one, or the Space's own data store). Set by AppController.
    @ObservationIgnored private let profileForSpace: (Space) -> WebProfile

    @ObservationIgnored private var controllers: [UUID: TabWebController] = [:]
    @ObservationIgnored weak var hostWindow: NSWindow?
    /// Set while the panic button hides this window's tabs (`BrowserWindowModel+Panic`).
    var panicCover: PanicCover?
    /// Toggles the panic button in every window (set by AppController); nil toggles just this one.
    @ObservationIgnored var onTogglePanic: (() -> Void)?
    /// Set by AppController.
    @ObservationIgnored var onSessionChange: (() -> Void)?
    /// Tabs opened, closed, moved, selected or changed title, address or loading state (for extensions).
    @ObservationIgnored var onTabsChange: (() -> Void)?
    @ObservationIgnored var openTabsProvider: (() -> [OpenTabInfo])?
    @ObservationIgnored var switchToTabHandler: ((OpenTabInfo) -> Void)?
    /// Asks AppController to delete a Space (it confirms, then updates every window).
    @ObservationIgnored var deleteSpaceHandler: ((Space) -> Void)?
    /// Which of Wisp's own pages (Settings, History…) covers the page card, if any. See `AppPage`.
    var appPage: AppPage?
    /// What the app pages need from the app. Set by AppController.
    @ObservationIgnored var appPageServices: AppPageServices?
    /// The section Settings shows in this window.
    let settingsNavigation = SettingsNavigation()
    @ObservationIgnored private var commandQueryTask: Task<Void, Never>?
    @ObservationIgnored private var suggestionCache: (key: SuggestionKey, rows: [CommandSuggestion])?
    @ObservationIgnored private var suggestionGeneration = 0
    /// Current memory/power/network state, from AppController's `SystemMonitor`.
    @ObservationIgnored var systemConditions: () -> SystemConditions = { SystemConditions() }
    /// The memory gauge (shown in the sidebar while a memory budget is set). Shared by every window.
    @ObservationIgnored var performance: PerformanceState?
    /// The Spotify mini player, shared by every window; nil while the feature is off. Set by AppController.
    var miniPlayer: SpotifyPlayer?
    /// Proton VPN, shared by every window; nil while the feature is off. Set by AppController.
    var vpn: ProtonVPN?
    /// Created the first time a page is worth pre-rendering ("Connect early and preload pages" only).
    @ObservationIgnored private var prerenderer: Prerenderer?
    /// Shared by all windows; set by AppController. Read by the Shields panel for its status line.
    @ObservationIgnored var shields: ShieldsService?
    /// Shared by all windows; set by AppController. The bridge exists once an extension is on.
    @ObservationIgnored var extensions: ExtensionsService?
    @ObservationIgnored var extensionBridgeProvider: (() -> ExtensionBridge?)?
    /// An "Add to Wisp" install in progress in this window.
    var extensionInstall: ExtensionInstallState?
    /// Reader, per tab: the article shown over the page while Reader is open.
    var readerArticles: [UUID: ReaderArticle] = [:]
    /// Page translation for this window, made the first time a page is checked (Translate pages feature).
    var translation: PageTranslationModel?
    /// A short note shown over the page for a moment ("No video on this page").
    var pageToolNote: String?
    @ObservationIgnored var pageToolNoteTask: Task<Void, Never>?
    /// Watches each tab's web view for sound (Audio feature).
    @ObservationIgnored var audioObservers: [UUID: AudioObserver] = [:]
    /// Background tabs whose page finished loading but hasn't been checked for Reader and Translate yet. The
    /// check runs when the tab is shown, so background pages don't get two extra script worlds each.
    @ObservationIgnored var pendingPageChecks: Set<UUID> = []
    /// Boosts, notes, clipboard history and focus, shared by every window. Set by AppController.
    @ObservationIgnored var powerTools: PowerTools?
    /// Clipboard history for the command bar, while it's on. Set by AppController.
    @ObservationIgnored var clipboardProvider: (() -> ClipboardHistory?)?
    @ObservationIgnored var copyFromClipboardHistory: ((String) -> Void)?
    /// The panel beside the page (notes or the boost editor), if one is open.
    var sidePanel: SidePanel?
    /// Side apps' pages and panel, made the first time one opens (`sideAppsHost()`).
    var sideApps: SideAppsHost?
    /// The tab whose page is being zapped (boost: click to hide), if any.
    var zappingTabID: UUID?
    /// The tab where you're picking a part of the page to watch, if any.
    var watchPickTabID: UUID?
    var livePickID: UUID?
    /// Page watch's store (regular windows only), made on first use.
    @ObservationIgnored var pageWatchesProvider: (() -> PageWatchStore)?
    /// The site whose daily time limit just ran out on the selected tab: the page blows away (`TimeUpOverlay`).
    var timeUp: TimeUpState?
    /// "Make Web App" sheet for the selected page.
    var webAppDraft: WebAppDraft?
    /// The downloads list (a popover from the toolbar's downloads button).
    var showsDownloads = false
    /// The assistant's state in this window (its chats and summaries), made when the assistant is first used.
    @ObservationIgnored var assistantState: AnyObject?
    /// The assistant's orb in the page's corner, made when it's first shown.
    @ObservationIgnored lazy var orb = AssistantOrb()
    /// Study tools' state in this window (quiz, review, Explain simply, lecture notes), made when first used.
    /// Observed, so views reading `studyIfMade` appear once it exists.
    var studyStorage: AnyObject?
    /// The everyday helpers' state in this window (chips, auto picture in picture, peeks), made when first used.
    /// Observed, so chips appear once it exists.
    var conveniencesStorage: AnyObject?
    /// Tidy Tabs sheet.
    var showsTidyTabs = false
    /// Compare Tabs sheet.
    var showsCompareTabs = false
    var research: ResearchRequest?
    var selectionQuestion: SelectionQuestion?
    /// The sound mixer popover (every tab's own volume).
    var showsSoundMixer = false
    /// The Tools menu, and where it opened from (`ToolsMenu.swift`).
    var toolsMenu: ToolsMenuAnchor?
    /// The pointer is in the window's top-left corner, so the window buttons show over the page (`WindowControlsPeek`).
    var cornerRevealsWindowControls = false
    /// The hidden sidebar is peeking in from the left, with room for the window buttons at its top.
    var peekRevealsWindowControls = false
    /// The window is in full screen (set by its controller), where macOS shows the window buttons itself.
    var isFullScreen = false
    /// The tab whose Rename Tab… box is open.
    var everydaySheet: EverydaySheet?
    var calculations: [Calculation] = []
    var overviewMatches = Set<UUID>()
    var searchingContents = false
    var renamingTabID: UUID?
    /// Reader's summary card per tab, while Reader is open (Page summaries set to automatic).
    var readerSummaries: [UUID: ReaderSummary] = [:]
    @ObservationIgnored var readerSummaryTasks: [UUID: Task<Void, Never>] = [:]
    /// True while the "tidy this Space?" prompt shows over the page (Tidy tabs set to automatic).
    var offersTidyTabs = false
    /// The Space's regular tab count when Tidy Tabs was last offered, so it isn't offered on every new tab.
    @ObservationIgnored var tidyOfferedAt: [UUID: Int] = [:]
    var extensionBridge: ExtensionBridge? { extensionBridgeProvider?() }

    init(id: UUID = UUID(), privateProfile: WebProfile? = nil,
         profileForSpace: @escaping (Space) -> WebProfile = { _ in .standard }, settings: SettingsStore,
         library: Library, snapshot: WindowSnapshot? = nil, initialSpaceID: UUID? = nil) {
        self.id = id
        self.privateProfile = privateProfile
        self.profileForSpace = profileForSpace
        self.settings = settings
        self.library = library
        let spaces = privateProfile == nil ? settings.settings.spaces : []
        let wanted = snapshot?.currentSpaceID ?? initialSpaceID
        spaceID = spaces.first { $0.id == wanted }?.id ?? spaces.first?.id ?? Space.home.id
        stores[spaceID] = TabStore()
        if let snapshot { restore(snapshot) }
    }

    @ObservationIgnored var privacyStorage: WindowPrivacy?
    var isDisposable: Bool { privateProfile?.isDisposable == true }
    var isPrivate: Bool { privateProfile != nil }
    var lightweight: Bool { settings.settings.lightweightMode || performance?.lightweight == true }
    var motion: MotionPreset { performance?.lightweight == true ? .off : settings.settings.motion }
    @ObservationIgnored var predictedTab: UUID?

    var selectedTab: BrowserTab? { store.selectedTab }

    // MARK: Spaces

    /// The Spaces this window offers (none in private windows).
    var spaces: [Space] { isPrivate ? [] : settings.settings.spaces }
    var currentSpace: Space? { spaces.first { $0.id == spaceID } }
    var theme: WispTheme { isPrivate ? .privateBrowsing : .space(currentSpace?.color ?? .breeze) }
    /// The current Space wears Sage, Wisp's look: its controls, pages and sidebar draw in Sage's style.
    var isSage: Bool { !isPrivate && currentSpace?.color == .sage }

    /// The current Space's tabs.
    var store: TabStore { stores[spaceID] ?? ensureStore(spaceID) }

    /// The current Space's website data (cookies, logins).
    var profile: WebProfile { profile(forSpace: spaceID) }

    func profile(forSpace id: UUID) -> WebProfile {
        if let privateProfile { return privateProfile }
        return profileForSpace(spaces.first { $0.id == id } ?? spaces.first ?? .home)
    }

    @discardableResult
    func ensureStore(_ id: UUID) -> TabStore {
        if let existing = stores[id] { return existing }
        let store = TabStore()
        stores[id] = store
        return store
    }

    /// The Space a tab belongs to, in this window.
    func spaceID(containing tabID: UUID) -> UUID? {
        stores.first { $0.value.tab(tabID) != nil }?.key
    }

    /// A tab in any of this window's Spaces.
    func tab(_ id: UUID) -> BrowserTab? {
        store.tab(id) ?? stores.values.lazy.compactMap { $0.tab(id) }.first
    }

    private func store(containing tabID: UUID) -> TabStore? {
        if store.tab(tabID) != nil { return store }
        return spaceID(containing: tabID).flatMap { stores[$0] }
    }

    /// The number of tabs in a Space, for the delete confirmation.
    func tabCount(inSpace id: UUID) -> Int { stores[id]?.tabs.count ?? 0 }

    /// Shows another Space. Its tabs (and their web views) were kept, so this is instant.
    /// `direction` (+1 next, -1 previous) says which way the sidebar slides; by default it follows the Spaces' order.
    func switchSpace(to id: UUID, direction: Int? = nil) {
        guard !isPrivate, id != spaceID, let newIndex = spaces.firstIndex(where: { $0.id == id }) else { return }
        let oldIndex = spaces.firstIndex { $0.id == spaceID } ?? 0
        spaceSwitchDirection = direction ?? (newIndex >= oldIndex ? 1 : -1)
        ensureStore(id)
        cancelSwitcher()
        prerenderer?.cancel()
        find.isPresented = false
        // Editing the old Space's address makes no sense in the new one.
        if commandBar.isPresented, commandBar.mode == .currentTab { dismissCommandBar() }
        store.selectedTab?.lastActivated = .now // its idle time (for tab sleep) starts now
        withMotion(motion) { spaceID = id }
        store.selectedTab?.lastActivated = .now
        sessionChanged()
        ModsController.play(.spaceSwitch)
        // Going to a locked Space asks straight away, while Wisp is the app you're using.
        if isLockedOut, NSApp.isActive { unlockWindow() }
    }

    /// Next or previous Space, wrapping around (⌘⌥→ / ⌘⌥←, or a two-finger swipe on the sidebar).
    func switchSpace(offset: Int) {
        guard let next = SpaceList.neighbor(of: spaceID, offset: offset, in: spaces) else { return }
        // Wrapping from the last Space to the first still slides onward, like the swipe that asked for it.
        switchSpace(to: next.id, direction: offset >= 0 ? 1 : -1)
    }

    /// ⌃1…⌃9.
    func switchSpace(number: Int) {
        let spaces = spaces
        guard spaces.indices.contains(number - 1) else { return }
        switchSpace(to: spaces[number - 1].id)
    }

    /// Moves a tab to another Space in this window. If that Space keeps different website data, the page
    /// reloads there (a web view can't change its data store), keeping its back/forward list.
    func moveTab(_ tabID: UUID, toSpace target: UUID) {
        guard target != spaceID(containing: tabID), let source = store(containing: tabID),
              let tab = source.tab(tabID), spaces.contains(where: { $0.id == target }) else { return }
        let sourceSpace = spaceID(containing: tabID) ?? spaceID
        if profile(forSpace: sourceSpace) !== profile(forSpace: target), let controller = controllers.removeValue(forKey: tabID) {
            tab.pendingInteractionState = controller.interactionStateData ?? tab.pendingInteractionState
            controller.tearDown()
        }
        withMotion(motion) {
            source.close(tabID, remember: false)
            ensureStore(target).add(tab, placement: newTabPlacement, select: true)
        }
        sessionChanged()
    }

    /// Closes a deleted Space's tabs. If it was showing, the window switches to `fallback` first.
    func removeSpace(_ id: UUID, fallback: UUID) {
        if spaceID == id {
            ensureStore(fallback)
            withMotion(motion) { spaceID = fallback }
        }
        // A hidden pre-rendered page may belong to the deleted Space; it would keep its data store alive.
        prerenderer?.cancel()
        prerenderer = nil
        guard let removed = stores.removeValue(forKey: id) else { return sessionChanged() }
        for tab in removed.tabs { controllers.removeValue(forKey: tab.id)?.tearDown() }
        sessionChanged()
    }

    /// Opens the sheet for a new Space.
    func beginNewSpace() {
        guard !isPrivate else { return }
        let existing = spaces
        spaceEditor = SpaceEditorState(space: Space(name: Space.suggestedName(existing: existing),
                                                    icon: "wisp.spark", color: Space.suggestedColor(existing: existing)),
                                       isNew: true)
    }

    func beginEditSpace(_ id: UUID? = nil) {
        guard let space = spaces.first(where: { $0.id == (id ?? spaceID) }) else { return }
        spaceEditor = SpaceEditorState(space: space, isNew: false)
    }

    /// Saves the Space sheet: adds the new Space (and shows it) or updates the edited one.
    func commitSpaceEditor() {
        guard let editor = spaceEditor else { return }
        spaceEditor = nil
        saveSpaceLock(editor.space) { [weak self] edited in
            guard let self else { return }
            let space = settings.saveSpace(edited)
            if editor.isNew { switchSpace(to: space.id) }
        }
    }

    func requestDeleteSpace(_ id: UUID? = nil) {
        guard spaces.count > 1, let space = spaces.first(where: { $0.id == (id ?? spaceID) }) else { return }
        deleteSpaceHandler?(space)
    }

    // MARK: Split view

    /// Whether a tab is on screen: the selected tab, or its partner in split view.
    func isVisible(_ id: UUID) -> Bool {
        id == store.selectedID || store.selectedSplit?.contains(id) == true
    }

    /// Shows a tab beside the selected one (tab context menu, or a tab dropped on the page's edge).
    func openInSplit(_ id: UUID, onLeft: Bool = false) {
        guard let selected = store.selectedID, selected != id, store.tab(id) != nil else { return }
        withMotion(motion) { store.makeSplit(id, with: selected, onLeft: onLeft) }
        sessionChanged()
    }

    /// The tab being dragged was dropped on the left or right half of the page.
    func splitDraggedTab(onLeft: Bool) -> Bool {
        guard let dragged = draggingTabID, store.tab(dragged) != nil else { return false }
        endDrag()
        // In split view, the dragged tab replaces the pane on that side and pairs with the focused tab.
        guard let selected = store.selectedID, dragged != selected else { return false }
        openInSplit(dragged, onLeft: onLeft)
        return true
    }

    func exitSplit(_ id: UUID? = nil) {
        guard let id = id ?? store.selectedID, store.split(containing: id) != nil else { return }
        withMotion(motion) { store.removeSplit(containing: id) }
        sessionChanged()
    }

    func swapSplit() {
        guard let id = store.selectedID else { return }
        withMotion(motion) { store.swapSplit(containing: id) }
        sessionChanged()
    }

    func setSplitFraction(_ fraction: Double) {
        guard let id = store.selectedID else { return }
        store.setSplitFraction(fraction, containing: id)
        sessionChanged()
    }

    // MARK: Auto-archive

    /// Every tab in every Space, as the archive policy sees it. Each Space's selected tab (and its split
    /// partner) is protected. Private windows never archive.
    func archiveCandidates() -> [ArchiveCandidate] {
        guard !isPrivate else { return [] }
        return stores.values.flatMap { store -> [ArchiveCandidate] in
            let shown = store.selectedSplit.map { [$0.left, $0.right] } ?? store.selectedID.map { [$0] } ?? []
            return store.tabs.map {
                ArchiveCandidate(id: $0.id, lastActive: $0.lastActivated, isPinned: $0.isPinned,
                                 isSelected: shown.contains($0.id))
            }
        }
    }

    /// Whether a tab's page is busy (audio, camera, unsent text), so archiving would interrupt it.
    func isBusy(_ id: UUID) async -> Bool {
        guard let controller = controllers[id], controller.webView != nil else { return false }
        return await controller.isBusy()
    }

    /// Closes the tabs and returns what Archived Tabs should keep (empty tabs aren't kept).
    func archive(_ ids: [UUID]) -> [ArchivedTab] {
        var archived: [ArchivedTab] = []
        for id in ids {
            guard let space = spaceID(containing: id), let owner = stores[space], let tab = owner.tab(id),
                  !isVisible(id) else { continue }
            if let url = tab.url {
                archived.append(ArchivedTab(url: url, title: tab.displayTitle, spaceID: space, archivedAt: .now))
            }
            controllers.removeValue(forKey: id)?.tearDown()
            withMotion(motion) { _ = owner.close(id, remember: false) }
        }
        if !archived.isEmpty || !ids.isEmpty { sessionChanged() }
        return archived
    }

    /// Reopens an archived tab in its Space (if it still exists), or the current one.
    func reopenArchived(_ entry: ArchivedTab) {
        if let space = entry.spaceID, spaces.contains(where: { $0.id == space }) { switchSpace(to: space) }
        openNewTab(url: entry.url)
        tabArchive?.remove(entry.id)
        closeAppPage()
    }

    // MARK: Peek

    /// Opens a link in a floating preview over the window. The page it was opened from stays put.
    func openPeek(_ url: URL, profile peekProfile: WebProfile? = nil) {
        closePeek()
        let tab = BrowserTab(url: url)
        tab.favicon = FaviconLoader.shared.cached(host: url.host())
        let controller = TabWebController(tab: tab, profile: peekProfile ?? profile)
        controller.delegate = self
        peekController = controller
        controller.ensureWebView()
        withMotion(motion) { peekTab = tab }
    }

    var peekWebView: WKWebView? { peekController?.webView }

    func closePeek() {
        guard let controller = peekController else { return }
        peekController = nil
        controller.tearDown()
        withMotion(motion) { peekTab = nil }
        if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
    }

    /// Keeps the peeked page as a real tab (its web view moves over, so nothing reloads).
    func openPeekAsTab() {
        guard let controller = peekController, let tab = peekTab else { return }
        peekController = nil
        controllers[tab.id] = controller
        withMotion(motion) {
            peekTab = nil
            store.add(tab, placement: newTabPlacement, select: true)
        }
        sessionChanged()
    }

    /// Makes a page that lived outside the tabs (a side app) a real tab, keeping its web view.
    func adoptAsTab(_ controller: TabWebController) {
        controller.delegate = self
        controllers[controller.tab.id] = controller
        withMotion(motion) { store.add(controller.tab, placement: newTabPlacement, select: true) }
        sessionChanged()
    }

    /// Escape: closes Peek or the tab overview. Returns false when neither was open.
    func handleEscape() -> Bool {
        if livePickID != nil { stopWatchPick(); return true }
        if closeAppPageForEscape() { return true }
        if showsOverview { closeOverview(); return true }
        if peekTab != nil { closePeek(); return true }
        if !store.multiSelection.isEmpty { clearTabMultiSelection(); return true }
        if isZen { toggleZen(); return true }
        return false
    }

    // MARK: Tab overview

    /// The overview's tabs: this Space's, pinned first, filtered by what's typed.
    var overviewTabs: [BrowserTab] {
        let words = overviewQuery.lowercased().split(separator: " ")
        return store.orderedTabs.filter { tab in
            let haystack = (tab.displayTitle + " " + (tab.url?.absoluteString ?? "")).lowercased()
            return overviewMatches.contains(tab.id) || words.allSatisfy { haystack.contains($0) }
        }
    }

    func discardProtectedPreviews() {
        for tab in allTabs where isProtected(tab.url) || isProtected(liveWebView(for: tab.id)?.url) {
            overviewThumbnails[tab.id] = nil
            tab.sleepSnapshot = nil
            if tab.sleepSnapshotIsStored {
                SleepSnapshotStore.shared.remove(for: tab.id)
                tab.sleepSnapshotIsStored = false
            }
        }
    }

    func toggleOverview() {
        if showsOverview { closeOverview() } else { showOverview() }
    }

    /// Shows every tab in the Space as a grid of small thumbnails. Thumbnails are taken now (live pages) or
    /// come from tab sleep, and are dropped when the overview closes.
    func showOverview() {
        guard !store.tabs.isEmpty else { return }
        dismissCommandBar()
        overviewQuery = ""
        withMotion(motion) { showsOverview = true }
        for tab in store.tabs {
            guard !isProtected(tab.url), !isProtected(liveWebView(for: tab.id)?.url) else { continue }
            if let data = tab.loadSleepSnapshot(), let image = Self.thumbnail(from: data, maxPixels: 720) {
                overviewThumbnails[tab.id] = image
            } else if let webView = controllers[tab.id]?.webView, webView.bounds.width > 0 {
                let configuration = WKSnapshotConfiguration()
                configuration.afterScreenUpdates = false
                configuration.snapshotWidth = 360
                let id = tab.id
                webView.takeSnapshot(with: configuration) { [weak self] image, _ in
                    guard let self, self.showsOverview, !self.isProtected(tab.url), !self.isProtected(webView.url), let image else { return }
                    self.overviewThumbnails[id] = image
                }
            }
        }
    }

    /// Decodes a sleep snapshot at card size (about 1 MB) instead of full size (about 4 MB).
    private static func thumbnail(from data: Data, maxPixels: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxPixels]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2))
    }

    func closeOverview() {
        guard showsOverview else { return }
        withMotion(motion) { showsOverview = false }
        overviewMatches.removeAll()
        searchingContents = false
        overviewThumbnails = [:]
        if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
    }

    func selectFromOverview(_ id: UUID) {
        closeOverview()
        select(id)
    }

    // MARK: Mini windows

    /// Takes over a page from a mini window as a new tab in the current Space. Its web view moves as is.
    func adoptFromMiniWindow(_ controller: TabWebController) {
        let tab = controller.tab
        controller.delegate = self
        controllers[tab.id] = controller
        withMotion(motion) { store.add(tab, placement: newTabPlacement, select: true) }
        sessionChanged()
    }

    // MARK: Moving tabs between windows

    /// Takes a tab out of this window to move it to another one (an extension's
    /// `chrome.windows.create({tabId})`), with its live page if it has one. Not remembered as closed.
    func handOff(_ id: UUID) -> (tab: BrowserTab, controller: TabWebController?)? {
        guard let owner = store(containing: id), owner.tab(id) != nil else { return nil }
        privacyStorage?.endAccess(tab: id)
        let controller = controllers.removeValue(forKey: id)
        guard let tab = withMotion(motion, { owner.close(id, remember: false) }) else { return nil }
        // This window's per-page state (audio watching, translation) stays behind.
        if let webView = controller?.webView { pageToolsWillTearDown(webView, for: tab) }
        sessionChanged()
        return (tab, controller)
    }

    /// Adds a tab handed off by another window to the current Space. A live page moves as is when it uses
    /// the same website data as this Space; otherwise it reloads here from where it was.
    func adopt(_ tab: BrowserTab, controller: TabWebController?) {
        if let controller {
            if controller.profile === profile(forSpace: spaceID) {
                controller.delegate = self
                controllers[tab.id] = controller
            } else {
                controller.tearDown() // keeps the history and scroll in `tab.pendingInteractionState`
            }
        }
        withMotion(motion) { store.add(tab, placement: newTabPlacement, select: true) }
        sessionChanged()
    }

    // MARK: Tabs

    func controller(for tab: BrowserTab) -> TabWebController {
        if let existing = controllers[tab.id] { return existing }
        let controller = TabWebController(tab: tab, profile: profile(forSpace: spaceID(containing: tab.id) ?? spaceID))
        controller.delegate = self
        controllers[tab.id] = controller
        return controller
    }

    func hasLiveWebView(_ tab: BrowserTab) -> Bool { controllers[tab.id]?.webView != nil }

    /// A tab's web view if it has one right now (nil while it sleeps). Doesn't create anything.
    func liveWebView(for id: UUID) -> WKWebView? { controllers[id]?.webView }

    /// A tab's controller if it has one already. Doesn't create anything.
    func existingController(for id: UUID) -> TabWebController? { controllers[id] }

    /// Every tab in the window, Space by Space in sidebar order (what extensions see as the window's tabs).
    /// Drops closed tabs on `sites` from Reopen Closed Tab in every Space (`SiteForgetter`).
    func forgetClosedTabs(onSites sites: Set<String>) {
        for store in stores.values { store.forgetClosed { ForgetOnClose.site(for: $0).map(sites.contains) ?? false } }
        store.forgetClosed { ForgetOnClose.site(for: $0).map(sites.contains) ?? false }
    }

    var allTabs: [BrowserTab] {
        if isPrivate { return store.tabs }
        return spaces.compactMap { stores[$0.id] }.flatMap(\.tabs)
    }

    var selectedController: TabWebController? { selectedTab.map(controller(for:)) }

    private var newTabPlacement: TabPlacement { settings.settings.layout.isSidebar ? .start : .end }

    /// - Parameter target: the store to add it to (a link opened from a tab goes in that tab's Space).
    @discardableResult
    func openNewTab(url: URL?, select: Bool = true, placement: TabPlacement? = nil,
                    in target: TabStore? = nil) -> BrowserTab {
        let tab = BrowserTab(url: url)
        tab.favicon = FaviconLoader.shared.cached(host: url?.host())
        let target = target ?? store
        withMotion(motion) { target.add(tab, placement: placement ?? newTabPlacement, select: select) }
        if url != nil { controller(for: tab).ensureWebView() }
        sessionChanged()
        if target === store { considerOfferingTidyTabs() }
        ModsController.play(.tabOpen)
        return tab
    }

    /// Selects a tab, switching to its Space first if it's in another one.
    func select(_ id: UUID) {
        closeAppPage() // picking a tab, even the current one, goes back to the web
        if store.tab(id) == nil, let other = spaceID(containing: id) { switchSpace(to: other) }
        guard id != store.selectedID else { return }
        withMotion(motion) { store.select(id) }
        find.isPresented = false
        sessionChanged()
    }

    func close(_ id: UUID) {
        let owner = store(containing: id) ?? store
        controllers.removeValue(forKey: id)?.tearDown()
        withMotion(motion) { _ = owner.close(id) }
        sessionChanged()
        ModsController.play(.tabClose)
        SiteForgetter.shared.somethingClosed()
    }

    /// ⌘W: closes the tab, or the window if no Space has tabs left.
    func closeSelectedTab() {
        if appPage != nil {
            closeAppPage()
        } else if commandBar.isPresented, !store.tabs.isEmpty {
            dismissCommandBar()
        } else if isLockedOut {
            NSSound.beep() // never close tabs you can't see
        } else if let id = store.selectedID {
            close(id)
        } else if stores.values.allSatisfy(\.tabs.isEmpty) {
            hostWindow?.performClose(nil)
        } else {
            NSSound.beep() // an empty Space; the window still has tabs in other Spaces
        }
    }

    func reopenClosedTab() {
        guard let closed = store.popClosed() else { return }
        let tab = BrowserTab(url: closed.url, title: closed.title, isPinned: closed.isPinned,
                             interactionState: closed.interactionState)
        tab.mark = closed.mark
        tab.openedAt = closed.openedAt
        tab.customTitle = closed.customTitle
        tab.folderID = closed.folderID // dropped by the store if that folder is gone
        tab.favicon = FaviconLoader.shared.cached(host: closed.url?.host())
        withMotion(motion) { store.insert(tab, at: closed.index) }
        sessionChanged()
    }

    func duplicate(_ id: UUID) {
        guard let tab = store.tab(id) else { return }
        let copy = BrowserTab(url: tab.url, title: tab.title, interactionState: controllers[id]?.interactionStateData)
        copy.mark = tab.mark
        copy.favicon = tab.favicon
        withMotion(motion) { store.add(copy, placement: .after(id)) }
        sessionChanged()
    }

    func togglePin(_ id: UUID) {
        guard let tab = store.tab(id) else { return }
        withMotion(motion) { store.setPinned(id, !tab.isPinned) }
        sessionChanged()
    }

    func copyLink(_ id: UUID? = nil) {
        guard var url = (id.flatMap(store.tab) ?? selectedTab)?.url else { return }
        if settings.settings.cleanLinks { url = LinkCleaner.clean(url) ?? url }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        showPageToolNote("Link copied")
    }

    // MARK: Shields

    /// Whether Shields protect the selected tab's site (false when they're off everywhere).
    var shieldsOnForSelectedSite: Bool {
        settings.settings.shieldsLevel != .off
            && !ShieldsSite.matches(selectedTab?.url, anyOf: settings.settings.shieldsOffSites)
    }

    /// Sets how strict WebKit is with the selected tab's site, then reloads it: the level applies per page load.
    func setHardeningForSelectedSite(_ level: HardeningLevel) {
        guard let tab = selectedTab else { return }
        settings.update { $0.hardening.set(level, for: tab.url) }
        // The profile hears about it through AppController too, but the reload below must already see it.
        profile.hardening = settings.settings.hardening
        controller(for: tab).reload()
    }

    /// Turns Shields on or off for the selected tab's site, then reloads it so the change shows.
    func setShieldsForSelectedSite(_ on: Bool) {
        guard let tab = selectedTab, let key = ShieldsSite.key(for: tab.url) else { return }
        settings.update { settings in
            // Turning them back on also clears a parent-domain entry that covered this site.
            if on {
                settings.shieldsOffSites = settings.shieldsOffSites.filter { !ShieldsSite.matches(tab.url, anyOf: [$0]) }
            } else {
                settings.shieldsOffSites.insert(key)
            }
        }
        // The profile hears about it through AppController too, but the reload below must already see it.
        profile.shieldsOffSites = settings.settings.shieldsOffSites
        controller(for: tab).reload()
    }

    func selectNumber(_ number: Int) {
        withMotion(motion) { store.selectNumber(number) }
    }

    func selectAdjacent(_ offset: Int) {
        withMotion(motion) { store.selectAdjacent(offset) }
    }

    func toggleSidebar() {
        if isZen { toggleZen(); return }
        withMotion(motion) { isSidebarVisible.toggle() }
        sessionChanged()
    }

    /// Frees every web view when the window closes (or when the app quits).
    func tearDownAll() {
        peekController?.tearDown()
        peekController = nil
        sideApps?.tearDown()
        controllers.values.forEach { $0.tearDown() }
        controllers.removeAll()
    }

    // MARK: Tab sleep

    /// Background tabs that currently have a web view, for `TabSleepPolicy`.
    func sleepCandidates() -> [TabSleepCandidate] {
        stores.values.flatMap(\.tabs).compactMap { tab in
            guard hasLiveWebView(tab) else { return nil }
            return TabSleepCandidate(id: tab.id, lastActive: tab.lastActivated,
                                     isSelected: isVisible(tab.id) || videoWindowTabID == tab.id,
                                     isLoading: tab.isLoading)
        }
    }

    /// Sleeps a background tab unless its page is busy (audio, camera, unsaved text). `force` skips the
    /// busy check (the "Sleep Tab" menu item is an explicit request).
    @discardableResult
    func sleepTab(_ id: UUID, force: Bool = false) async -> Bool {
        guard !isVisible(id), videoWindowTabID != id, let controller = controllers[id], controller.webView != nil
        else { return false }
        if !force, await controller.isBusy() { return false }
        let preview = !isProtected(controller.tab.url) && !isProtected(controller.webView?.url)
        return await controller.sleep(allowSnapshot: preview) { [weak self] in
            if preview, self?.isProtected(controller.tab.url) == true || self?.isProtected(controller.webView?.url) == true { return false }
            guard let self else { return false }
            return !self.isVisible(id) && self.videoWindowTabID != id && self.tab(id) != nil
        }
    }

    /// Light sleep: these tabs drop the earlier pages WebKit keeps for instant Back/Forward.
    func dropCachedPages(_ ids: [UUID]) {
        for id in ids { controllers[id]?.dropCachedPages() }
    }

    /// Ends WebKit's spare page processes (shared app-wide, so any live tab can ask).
    func clearSpareProcesses() {
        controllers.values.first { $0.webView != nil }?.clearSpareProcesses()
    }

    func canSleep(_ id: UUID) -> Bool {
        !isVisible(id) && controllers[id]?.webView != nil
    }

    // MARK: Navigation

    func goBack() { selectedController?.goBack() }
    func goForward() { selectedController?.goForward() }
    func reload() { selectedController?.reload() }
    func reloadFromOrigin() { selectedController?.reloadFromOrigin() }
    func stopLoading() { selectedController?.stopLoading() }
    func zoom(_ direction: Int) { selectedController?.zoom(by: direction) }

    func printPage() {
        guard let webView = selectedController?.webView, let window = hostWindow else { return }
        let operation = webView.printOperation(with: .shared)
        operation.view?.frame = webView.bounds
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    // MARK: Command bar

    /// No page in the selected pane: the start page is showing.
    var showsStartPage: Bool {
        guard let tab = selectedTab else { return true }
        return tab.url == nil && !hasLiveWebView(tab)
    }

    /// A new-tab search over the start page sits inside it (in the search field's spot) instead of floating
    /// over a dimmed window, so the tiles stay visible and clickable.
    var commandBarIsInline: Bool {
        commandBar.isPresented && commandBar.mode == .newTab && showsStartPage
    }

    func openStartLink(_ url: URL) {
        if commandBar.isPresented { dismissCommandBar() }
        navigate(to: url, mode: showsStartPage ? .currentTab : .newTab, typed: false)
    }

    var allowsPasswordSuggestions: Bool {
        !commandBar.isPresented && appPage == nil && !showsOverview && !isLockedOut && panicCover == nil
    }

    func presentCommandBar(_ mode: CommandBarMode) {
        if let hostWindow { WispWebView.windowCovered(hostWindow) }
        closeAppPage()
        if mode == .newTab, settings.settings.polish.startOnNewTab, !showsStartPage, !isPrivate {
            openNewTab(url: nil)
        }
        let mode: CommandBarMode = selectedTab?.url == nil ? .newTab : mode
        commandBar.mode = mode
        commandBar.text = mode == .currentTab ? (selectedTab?.url?.absoluteString ?? "") : ""
        commandBar.completion = nil
        commandBar.history = []
        commandBar.searchSuggestions = []
        commandBar.selectedIndex = 0
        commandBar.isAnswering = false
        suggestionGeneration += 1
        find.isPresented = false
        withMotion(motion) { commandBar.isPresented = true }
    }

    func dismissCommandBar() {
        guard commandBar.isPresented else { return }
        commandQueryTask?.cancel()
        prerenderer?.cancel()
        withMotion(motion) { commandBar.isPresented = false }
        if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
    }

    /// Called on every keystroke. Deleting never autocompletes (so backspace removes the completion).
    func setCommandText(_ text: String, isDeletion: Bool) {
        let previousFull = commandBar.effectiveText
        commandBar.text = text
        commandBar.selectedIndex = 0
        // Keep showing the old completion while the new query runs, if it still fits.
        if !isDeletion, commandBar.completion != nil, previousFull.lowercased().hasPrefix(text.lowercased()),
           previousFull.count > text.count {
            commandBar.completion = String(previousFull.dropFirst(text.count))
        } else {
            commandBar.completion = nil
        }
        refreshCommandSources(allowCompletion: !isDeletion)
    }

    /// Right arrow / End: the completion becomes real text.
    func acceptCompletion() {
        guard let completion = commandBar.completion else { return }
        commandBar.text += completion
        commandBar.completion = nil
    }

    private func refreshCommandSources(allowCompletion: Bool) {
        commandQueryTask?.cancel()
        let text = commandBar.text
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !usesWorkflowPrefix, !trimmed.hasPrefix("=") else {
            commandBar.history = []
            commandBar.searchSuggestions = []
            commandBar.pageMatches = []
            commandBar.completion = nil
            return
        }
        let wantsSuggestions = settings.settings.searchSuggestionsEnabled && !isPrivate
        let engine = settings.settings.searchEngine
        let looksLikeURL: Bool = if case .url = URLInputResolver.resolve(trimmed) { true } else { false }
        commandQueryTask = Task { @MainActor [weak self, library] in
            let history = await library.searchHistory(trimmed, limit: 12)
            guard let self, !Task.isCancelled, self.commandBar.text == text else { return }
            self.commandBar.history = history
            if allowCompletion {
                self.commandBar.completion = InlineAutocomplete.completion(for: text, candidates: history)
            }
            self.updatePrerender()
            self.updatePreconnect()
            let matches = looksLikeURL ? [] : await self.pageTextMatches(for: trimmed)
            guard !Task.isCancelled, self.commandBar.text == text else { return }
            if self.commandBar.pageMatches != matches { self.commandBar.pageMatches = matches }
            guard wantsSuggestions, !looksLikeURL || trimmed.count < 4 else {
                self.commandBar.searchSuggestions = []
                return
            }
            try? await Task.sleep(for: .milliseconds(120)) // debounce network
            guard !Task.isCancelled else { return }
            let suggestions = await library.suggestionService.suggestions(for: trimmed, engine: engine,
                                                                          through: self.profile.proxiedSession)
            guard !Task.isCancelled, self.commandBar.text == text else { return }
            self.commandBar.searchSuggestions = suggestions
        }
    }

    /// Pre-renders the top row when we're confident it will be opened (new-tab mode only: navigating the
    /// current tab must keep its back/forward list, which a swapped-in web view would lose).
    private func updatePrerender() {
        let allowed = commandBar.mode == .newTab && !showsStartPage
            && PrefetchPolicy.allowsPrerender(settings.settings.prefetch, systemConditions())
        let candidate = allowed
            ? PrefetchPolicy.prerenderCandidate(top: commandSuggestions.first, typedText: commandBar.text,
                                                history: commandBar.history, bookmarks: library.bookmarks)
            : nil
        guard candidate != nil || prerenderer != nil else { return }
        let size = hostWindow?.contentLayoutRect.size ?? CGSize(width: 1200, height: 800)
        if let existing = prerenderer, existing.profile !== profile { existing.cancel(); prerenderer = nil }
        if prerenderer == nil { prerenderer = Prerenderer(profile: profile) }
        prerenderer?.update(candidate, size: size)
    }

    /// Connect early: opens a connection to the top row's server while you type (a page you know, or your search
    /// engine), so Return skips DNS, TCP and TLS. Works in both modes, since it only warms the network.
    private func updatePreconnect() {
        guard PrefetchPolicy.allowsPreconnect(settings.settings.prefetch, systemConditions()),
              let target = PrefetchPolicy.preconnectTarget(top: commandSuggestions.first, typedText: commandBar.text,
                                                           history: commandBar.history, bookmarks: library.bookmarks)
        else { return }
        profile.preconnect(to: target)
    }

    /// Pointing at a tab without a live page (asleep, or not opened since launch) opens a connection to its site,
    /// so waking it skips the handshake.
    func warmUpTab(_ id: UUID) {
        guard liveWebView(for: id) == nil, let url = tab(id)?.url,
              PrefetchPolicy.allowsPreconnect(settings.settings.prefetch, systemConditions()) else { return }
        profile(forSpace: spaceID(containing: id) ?? spaceID).preconnect(to: url)
    }

    /// Drops any hidden page (memory pressure, settings change).
    func cancelPrerender() {
        prerenderer?.cancel()
    }

    /// The rows for what's typed. Remembered until the text, mode, history or suggestions change, because the
    /// panel, hover, arrow keys, submit and pre-render all ask for them and building them scans every open tab
    /// and bookmark. Opening the bar starts fresh, so open tabs are current each time.
    var commandSuggestions: [CommandSuggestion] {
        if usesWorkflowPrefix { return workflowRows() }
        let typed = commandBar.effectiveText.trimmingCharacters(in: .whitespaces)
        if typed.hasPrefix("=") {
            let expression = String(typed.dropFirst()).trimmingCharacters(in: .whitespaces)
            let results = expression.isEmpty ? Array(calculations.prefix(6)) : [Calculation(expression)].compactMap { $0 }
            return results.map {
                .answer(InlineAnswer(kind: .calculation, result: $0.answer, detail: $0.expression, copyText: $0.answer))
            }
        }
        let key = SuggestionKey(text: commandBar.effectiveText, mode: commandBar.mode, inline: commandBarIsInline,
                                history: commandBar.history,
                                searchSuggestions: commandBar.searchSuggestions, bookmarks: library.bookmarks.count,
                                generation: suggestionGeneration, pageMatches: commandBar.pageMatches,
                                answers: commandBar.answersRevision, answering: commandBar.isAnswering)
        if let cached = suggestionCache, cached.key == key { return cached.rows }
        let rows = buildCommandSuggestions()
        suggestionCache = (key, rows)
        return rows
    }

    private struct SuggestionKey: Equatable {
        let text: String
        let mode: CommandBarMode
        let inline: Bool
        let history: [HistoryEntry]
        let searchSuggestions: [String]
        let bookmarks: Int
        let generation: Int
        let pageMatches: [PageTextMatch]
        let answers: Int
        let answering: Bool
    }

    private func buildCommandSuggestions() -> [CommandSuggestion] {
        // A new-tab bar is just the bar until you type: no list of other windows' tabs under it (on the start page
        // the tiles show instead).
        // While an answer shows, an empty field shows the answer instead.
        if commandBar.mode == .newTab || commandBar.isAnswering,
           commandBar.effectiveText.trimmingCharacters(in: .whitespaces).isEmpty { return [] }
        var tabs = openTabsProvider?() ?? openTabInfos()
        if commandBar.mode == .currentTab, let current = store.selectedID {
            tabs.removeAll { $0.tabID == current }
        }
        let sources = CommandSuggestionSources(openTabs: tabs, history: commandBar.history,
                                               bookmarks: library.bookmarks,
                                               searchSuggestions: commandBar.searchSuggestions)
        let current = settings.settings
        var rows = CommandSuggestionBuilder.suggestions(for: commandBar.effectiveText, sources: sources,
                                                        engine: current.searchEngine,
                                                        bangs: current.isEnabled(.bangs) ? current.customBangs : nil,
                                                        asks: asksInBar || (current.assistantMode(.commandBarQuestions) != .off
                                                            && chatIsAvailable),
                                                        detectsQuestions: current.assistantMode(.commandBarQuestions) == .automatic)
        // Wisp's own tools: "/" lists only tools; plain words add the best one or two after the top row.
        if let toolRows = toolSuggestionRows() {
            if ToolSearch.isToolQuery(commandBar.effectiveText) { return toolRows }
            rows.insert(contentsOf: toolRows, at: min(1, rows.count))
            rows = Array(rows.prefix(9))
        }
        // Quick answers ("5pm PST in London") on top, pages you read with those words lower down.
        rows = conveniencesCommandRows(rows)
        // Things you copied that match what you typed (clipboard history, when it's on).
        if let clipboard = clipboardProvider?(), rows.count < 9 {
            let text = commandBar.effectiveText.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count >= 2, !text.hasPrefix("!") {
                rows += clipboard.matching(text, limit: min(2, 9 - rows.count)).map { .clipboard(text: $0.text) }
            }
        }
        // "Ask in the bar": asking is always on offer, and first while following up on an answer.
        if asksInBar {
            rows = AskBarRows.rows(rows, for: commandBar.effectiveText, followingUp: commandBar.isAnswering)
        }
        return rows
    }

    func moveCommandSelection(_ delta: Int) {
        let count = commandSuggestions.count
        guard count > 0 else { return }
        commandBar.selectedIndex = min(max(commandBar.selectedIndex + delta, 0), count - 1)
    }

    func submitCommandBar() {
        let suggestions = commandSuggestions
        guard !suggestions.isEmpty else { return }
        let index = min(commandBar.selectedIndex, suggestions.count - 1)
        perform(suggestions[index])
    }

    func perform(_ suggestion: CommandSuggestion) {
        if usesWorkflowPrefix {
            if case .ask(let title) = suggestion { openWorkflow(title) }
            return
        }
        // A bang completion row ("!y" → YouTube) fills in "!yt " so the query can be typed next.
        // If that's already what's typed, it opens the site's home page instead.
        if case .bang(let bang, let query) = suggestion, query.isEmpty,
           commandBar.effectiveText.trimmingCharacters(in: .whitespaces).lowercased() != "!\(bang.trigger)" {
            setCommandText("!\(bang.trigger) ", isDeletion: true)
            return
        }
        // "Ask in the bar" answers under the field and keeps the bar open (requests to do something still plan in
        // the assistant panel).
        if case .ask(let question) = suggestion, asksInBar, !shouldAct(on: question) {
            askInBar(question)
            return
        }
        // A tool waiting for a page: the bar stays, and the row says so. Turning one on there changes its row.
        if case .tool(let tool, let status) = suggestion, status != .ready, tool.needsPage, !hasPageInFront {
            guard status == .off else { return }
            turnOn(tool)
            suggestionGeneration += 1
            commandBar.selectedIndex = commandSuggestions.firstIndex { $0.id == suggestion.id } ?? 0
            return
        }
        let mode = commandBar.mode
        // Grab a matching pre-rendered page before closing the command bar (which discards it).
        var prerendered: TabWebController?
        if mode == .newTab && !showsStartPage {
            switch suggestion {
            case .open(let url), .page(let url, _, _): prerendered = prerenderer?.take(matching: url)
            default: break
            }
        }
        dismissCommandBar()
        if let prerendered {
            let typed = if case .open = suggestion { true } else { false }
            adopt(prerendered, typed: typed)
            return
        }
        switch suggestion {
        case .open(let url):
            navigate(to: url, mode: mode, typed: true)
        case .page(let url, _, _):
            navigate(to: url, mode: mode, typed: false)
        case .search(let query, let engine), .searchSuggestion(let query, let engine):
            navigate(to: engine.searchURL(for: query), mode: mode, typed: false)
        case .bang(let bang, let query):
            if let url = bang.url(for: query) { navigate(to: url, mode: mode, typed: false) }
        case .ask(let question):
            askAssistant(question)
        case .clipboard(let text):
            copyFromClipboardHistory?(text)
            showPageToolNote("Copied")
        case .tool(let tool, let status):
            if status == .off { turnOn(tool) } else { perform(tool) }
        case .answer(let answer):
            if answer.kind == .calculation, let calculation = Calculation(answer.detail) {
                calculations = calculation.remembering(in: calculations)
            }
            copyInlineAnswer(answer)
        case .readPage(let match):
            navigate(to: match.url, mode: mode, typed: false)
        case .switchToTab(let info):
            if info.windowID == id {
                select(info.tabID)
            } else {
                switchToTabHandler?(info)
            }
        }
    }

    private func navigate(to url: URL, mode: CommandBarMode, typed: Bool) {
        if mode == .currentTab || showsStartPage, let tab = selectedTab {
            let controller = controller(for: tab)
            controller.nextVisitIsTyped = typed
            controller.load(url)
            sessionChanged()
        } else {
            let tab = openNewTab(url: nil)
            let controller = controller(for: tab)
            controller.nextVisitIsTyped = typed
            controller.load(url)
            tab.favicon = FaviconLoader.shared.cached(host: url.host())
        }
    }

    /// Shows a pre-rendered page as a new tab. Its web view already has the page, so it appears at once.
    private func adopt(_ controller: TabWebController, typed: Bool) {
        let tab = controller.tab
        if tab.favicon == nil { tab.favicon = FaviconLoader.shared.cached(host: tab.url?.host()) }
        controllers[tab.id] = controller
        withMotion(motion) { store.add(tab, placement: newTabPlacement, select: true) }
        controller.adoptPrerender(delegate: self, typed: typed)
        sessionChanged()
    }

    /// Opens a URL from a bookmark, menu or history list in a new tab.
    func open(_ url: URL, inBackground: Bool = false) {
        openNewTab(url: url, select: !inBackground)
    }

    // MARK: Bookmarks & favorites

    var isSelectedPageBookmarked: Bool { library.bookmark(for: selectedTab?.url) != nil }

    /// ⌘D: bookmarks the current page, or removes the bookmark if it already exists.
    func toggleBookmark() {
        guard let tab = selectedTab, let url = tab.url else { return }
        Task { @MainActor in
            if let existing = library.bookmark(for: url) {
                await library.removeBookmark(existing)
            } else {
                await library.addBookmark(url: url, title: tab.displayTitle, favorite: false)
            }
        }
    }

    func addFavorite(tabID: UUID) {
        guard let tab = store.tab(tabID), let url = tab.url else { return }
        Task { @MainActor in await library.addBookmark(url: url, title: tab.displayTitle, favorite: true) }
    }

    /// Favorites behave like Arc's: if a tab for that site is already open, go to it; otherwise open one.
    func openFavorite(_ bookmark: Bookmark) {
        let host = bookmark.url.host()
        let existing = store.tabs.first { URLInputResolver.normalizedKey($0.url ?? bookmark.url) == URLInputResolver.normalizedKey(bookmark.url) && $0.url != nil }
            ?? store.tabs.first { $0.url?.host() == host }
        if let existing {
            select(existing.id)
        } else if showsStartPage, appPage == nil {
            openStartLink(bookmark.url)
        } else {
            openNewTab(url: bookmark.url)
        }
    }

    /// A tab or link dropped on the favorites grid. Tabs keep their title; bare links use the site name.
    func addFavorite(url: URL) {
        let title = store.tabs.first { $0.url == url }?.displayTitle ?? URLInputResolver.normalizedKey(url)
        Task { @MainActor in await library.addBookmark(url: url, title: title, favorite: true) }
    }

    func isFavoriteActive(_ bookmark: Bookmark) -> Bool {
        guard let url = selectedTab?.url else { return false }
        return url.host() == bookmark.url.host()
    }

    // MARK: Drag to reorder

    func beginDrag(tab id: UUID) {
        draggingTabID = id
        draggingFavoriteID = nil
        draggingFolderID = nil
        watchForDragEnd()
    }

    func beginDrag(favorite id: Int64) {
        draggingFavoriteID = id
        draggingTabID = nil
        draggingFolderID = nil
        watchForDragEnd()
    }

    func beginDrag(folder id: UUID) {
        draggingFolderID = id
        draggingTabID = nil
        draggingFavoriteID = nil
        watchForDragEnd()
    }

    func endDrag() {
        draggingTabID = nil
        draggingFavoriteID = nil
        draggingFolderID = nil
        folderDropTargetID = nil
    }

    /// SwiftUI has no "drag ended" callback, and a drag dropped outside any target never calls our
    /// drop delegates. So while a drag is live, check a few times a second whether the mouse is up.
    private func watchForDragEnd() {
        Task { @MainActor [weak self] in
            while let self, self.draggingTabID != nil || self.draggingFavoriteID != nil || self.draggingFolderID != nil {
                try? await Task.sleep(for: .milliseconds(200))
                if NSEvent.pressedMouseButtons == 0 {
                    self.endDrag()
                    return
                }
            }
        }
    }

    /// Live reorder while dragging over a tab. Several picked tabs move together; a dragged folder moves whole.
    func moveDraggedTab(onto target: UUID) {
        if let folder = draggingFolderID {
            withMotion(motion) { store.moveFolder(folder, to: target) }
            sessionChanged()
            return
        }
        guard let dragged = draggingTabID, dragged != target else { return }
        // The one tab showing under a collapsed folder isn't a way in: its folder row is (else the tab vanishes).
        if let folder = store.tab(target)?.folderID, store.folder(folder)?.isCollapsed == true,
           store.tab(dragged)?.folderID != folder { return }
        withMotion(motion) { store.move(store.actionTargets(for: dragged), to: target) }
        sessionChanged()
    }

    func moveDraggedTab(toPinned pinned: Bool) {
        if let folder = draggingFolderID {
            withMotion(motion) { store.setFolderPinned(folder, pinned) }
            sessionChanged()
            return
        }
        guard let dragged = draggingTabID else { return }
        withMotion(motion) { store.moveToSection(store.actionTargets(for: dragged), pinned: pinned) }
        sessionChanged()
    }

    /// This window's tabs in recently-used order: the current Space's first, then the other Spaces'.
    func openTabInfos() -> [OpenTabInfo] {
        if isPrivate, isLockedOut { return [] }
        let spaces = spaces
        let order = ([spaceID] + spaces.map(\.id).filter { $0 != spaceID }).filter { !isSpaceHidden($0) }
        return order.flatMap { spaceID -> [OpenTabInfo] in
            guard let store = stores[spaceID] else { return [] }
            let byID = Dictionary(uniqueKeysWithValues: store.tabs.map { ($0.id, $0) })
            let spaceName = spaces.count > 1 ? spaces.first { $0.id == spaceID }?.name : nil
            let profileID = profile(forSpace: spaceID).id
            return store.recentOrder.compactMap { byID[$0] }.map {
                OpenTabInfo(windowID: id, tabID: $0.id, title: $0.displayTitle, url: $0.url, spaceName: spaceName,
                            profileID: profileID)
            }
        }
    }

    // MARK: Find in page

    func showFind() {
        guard selectedController?.webView != nil else { return }
        withMotion(motion) { find.isPresented = true }
    }

    func closeFind() {
        withMotion(motion) { find.isPresented = false }
        find.notFound = false
        if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
    }

    func findNext(backward: Bool = false) {
        guard let webView = selectedController?.webView, !find.query.isEmpty else {
            find.notFound = false
            return
        }
        let config = WKFindConfiguration()
        config.backwards = backward
        config.caseSensitive = false
        config.wraps = true
        webView.find(find.query, configuration: config) { [weak self] result in
            self?.find.notFound = !result.matchFound
        }
    }

    // MARK: Control-Tab

    func controlTabPressed(backward: Bool) {
        guard !store.tabs.isEmpty else { return }
        if settings.settings.ctrlTabBehavior == .inOrder {
            selectAdjacent(backward ? -1 : 1)
            return
        }
        if switcher == nil {
            switcher = TabSwitcherState(order: store.recentOrder)
            // Only show the overlay if Control is held, so a quick tap never flashes it.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard let self, self.switcher != nil else { return }
                withMotion(self.motion) { self.showsSwitcherOverlay = true }
            }
        }
        switcher?.advance(backward: backward)
    }

    var isSwitching: Bool { switcher != nil }

    func commitSwitcher() {
        guard let target = switcher?.current else { return cancelSwitcher() }
        switcher = nil
        withMotion(motion) { showsSwitcherOverlay = false }
        select(target)
    }

    func cancelSwitcher() {
        switcher = nil
        withMotion(motion) { showsSwitcherOverlay = false }
    }

    // MARK: Session

    func sessionChanged() {
        onSessionChange?()
        onTabsChange?()
    }

    func snapshot() -> WindowSnapshot {
        let order = isPrivate ? [spaceID] : spaces.map(\.id)
        let parts = order.compactMap { spaceID -> SpaceTabsSnapshot? in
            guard let store = stores[spaceID], !store.tabs.isEmpty || !store.folders.isEmpty else { return nil }
            let tabs = store.tabs.map { tab in
                TabSnapshot(id: tab.id, url: tab.url, title: tab.title, isPinned: tab.isPinned,
                            interactionState: controllers[tab.id]?.interactionStateData ?? tab.pendingInteractionState,
                            lastActivated: tab.lastActivated, customTitle: tab.customTitle,
                            customTitleIsAutomatic: tab.customTitle == nil ? nil : tab.customTitleIsAutomatic,
                            folderID: tab.folderID, mark: tab.mark, openedAt: tab.openedAt)
            }
            return SpaceTabsSnapshot(spaceID: spaceID, tabs: tabs, selectedTabID: store.selectedID,
                                     recentOrder: store.recentOrder, splits: store.splits.isEmpty ? nil : store.splits,
                                     folders: store.folders.isEmpty ? nil : store.folders)
        }
        return WindowSnapshot(id: id, tabs: [], selectedTabID: nil, recentOrder: [], frame: hostWindow?.frame,
                              isSidebarVisible: isSidebarVisible, spaces: parts, currentSpaceID: spaceID)
    }

    /// The open tab that a tab from Rewind already is: same tab, same page, same Space. It stays as it is, so nothing
    /// reloads and nothing typed in it is lost.
    private func unchangedTab(_ saved: TabSnapshot, inSpace id: UUID) -> BrowserTab? {
        stores[id]?.tab(saved.id).flatMap { $0.url == saved.url ? $0 : nil }
    }

    /// Includes sleeping tabs and windows that the selected moment would close completely.
    func displacedTabs(by snapshot: WindowSnapshot?) -> [BrowserTab] {
        let staying = Set((snapshot?.tabsBySpace(existing: spaces) ?? []).flatMap { part in
            part.tabs.compactMap { unchangedTab($0, inSpace: part.spaceID)?.id }
        })
        return allTabs.filter { !staying.contains($0.id) }
    }

    func mayLoseInput(_ tab: BrowserTab) async -> Bool {
        if let web = liveWebView(for: tab.id) {
            let risk = await FormEdits.mayLoseInput(in: web)
            return risk || liveWebView(for: tab.id) !== web
        }
        guard let state = tab.pendingInteractionState else { return false }
        return SavedPageState.cleaned(state) != state
    }

    /// Makes this window's tabs and Spaces what they were in `snapshot` (Rewind). Its frame and sidebar stay.
    func goBack(to snapshot: WindowSnapshot) {
        cancelSwitcher()
        prerenderer?.cancel()
        find.isPresented = false
        if commandBar.isPresented { dismissCommandBar() }
        closePeek()
        closeOverview()
        var keeping: [UUID: BrowserTab] = [:]
        for part in snapshot.tabsBySpace(existing: spaces) {
            for saved in part.tabs { if let tab = unchangedTab(saved, inSpace: part.spaceID) { keeping[tab.id] = tab } }
        }
        for id in Array(controllers.keys) where keeping[id] == nil && tab(id) != nil {
            controllers.removeValue(forKey: id)?.tearDown()
        }
        var then = snapshot.renamingTabs { keeping[$0.id] == nil ? UUID() : $0.id }
        then.isSidebarVisible = isSidebarVisible
        withMotion(motion) {
            appPage = nil
            for (id, store) in stores where !then.tabsBySpace(existing: spaces).contains(where: { $0.spaceID == id }) {
                store.restore(tabs: [], selectedID: nil, recentOrder: [])
            }
            restore(then, keeping: keeping)
            if let wanted = then.currentSpaceID, spaces.contains(where: { $0.id == wanted }) {
                ensureStore(wanted)
                spaceID = wanted
            }
        }
        if store.tabs.isEmpty { presentCommandBar(.newTab) }
        sessionChanged()
    }

    /// Opens one tab from a Rewind moment in its Space, behind the page in front.
    func reopen(_ saved: TabSnapshot, inSpace id: UUID) {
        let tab = BrowserTab(url: saved.url, title: saved.title, isPinned: saved.isPinned, interactionState: saved.interactionState)
        tab.mark = saved.mark
        tab.openedAt = saved.openedAt ?? saved.lastActivated ?? .now
        tab.customTitle = saved.customTitle
        tab.favicon = FaviconLoader.shared.cached(host: saved.url?.host())
        let target = spaces.contains { $0.id == id } ? ensureStore(id) : store
        withMotion(motion) { target.add(tab, placement: saved.isPinned ? .end : newTabPlacement, select: target.tabs.isEmpty) }
        sessionChanged()
    }

    private func restore(_ snapshot: WindowSnapshot, keeping: [UUID: BrowserTab] = [:]) {
        let existing = isPrivate ? [Space.home] : spaces
        var needIcons: [BrowserTab] = []
        for part in snapshot.tabsBySpace(existing: existing) {
            let tabs = part.tabs.map { saved in
                if let tab = keeping[saved.id] {
                    tab.isPinned = saved.isPinned
                    tab.folderID = saved.folderID
                    return tab
                }
                let tab = BrowserTab(id: saved.id, url: saved.url, title: saved.title, isPinned: saved.isPinned,
                                     interactionState: saved.interactionState)
                // Memory only here (this is the launch path); icons on disk are filled in just after.
                tab.favicon = FaviconLoader.shared.memoryCached(host: saved.url?.host())
                if tab.favicon == nil, tab.url != nil { needIcons.append(tab) }
                if let used = saved.lastActivated { tab.lastActivated = used }
                tab.mark = saved.mark
                tab.openedAt = saved.openedAt ?? saved.lastActivated ?? .now
                tab.customTitle = saved.customTitle
                tab.customTitleIsAutomatic = saved.customTitle != nil && saved.customTitleIsAutomatic == true
                tab.folderID = saved.folderID
                return tab
            }
            ensureStore(part.spaceID).restore(tabs: tabs, selectedID: part.selectedTabID, recentOrder: part.recentOrder,
                                              splits: part.splits ?? [], folders: part.folders ?? [])
        }
        isSidebarVisible = snapshot.isSidebarVisible ?? true
        if !needIcons.isEmpty {
            Task { @MainActor in
                await Task.yield()
                for tab in needIcons where tab.favicon == nil {
                    tab.favicon = FaviconLoader.shared.cached(host: tab.url?.host())
                }
            }
        }
    }
}

// MARK: - TabWebControllerDelegate

extension BrowserWindowModel: TabWebControllerDelegate {
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {
        if controller === peekController {
            openNewTab(url: url, select: !inBackground)
            return
        }
        openNewTab(url: url, select: !inBackground, placement: .after(controller.tab.id),
                   in: store(containing: controller.tab.id))
    }

    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView? {
        let tab = BrowserTab()
        // Same profile and Space as the page that opened it (WebKit requires the opener's data store).
        let popup = TabWebController(tab: tab, profile: controller.profile, popupConfiguration: configuration)
        popup.delegate = self
        controllers[tab.id] = popup
        let webView = popup.ensureWebView()
        let target = store(containing: controller.tab.id) ?? store
        withMotion(motion) { target.add(tab, placement: .after(controller.tab.id), select: !inBackground) }
        sessionChanged()
        return webView
    }

    func tabControllerDidRequestClose(_ controller: TabWebController) {
        if controller === peekController { return closePeek() }
        close(controller.tab.id)
    }

    /// ⇧-click opens any link in Peek. A pinned tab's link to another site opens there too (Arc's behavior),
    /// so the pinned page stays where it is.
    func tabController(_ controller: TabWebController, peekAt url: URL, shiftClicked: Bool) -> Bool {
        guard controller !== peekController else { return false }
        let fromPinned = settings.settings.peekFromPinnedTabs && controller.tab.isPinned
            && ShieldsStats.site(for: url) != controller.tab.url.flatMap(ShieldsStats.site(for:))
        guard shiftClicked || fromPinned else { return false }
        openPeek(url, profile: controller.profile)
        return true
    }

    func tabControllerStateDidChange(_ controller: TabWebController) {
        sessionChanged()
    }

    func tabControllerPropertiesDidChange(_ controller: TabWebController) {
        guard controller !== peekController else { return }
        onTabsChange?()
        // Back/forward pages and single-page sites change the title after the page finished loading.
        if !controller.tab.isLoading { refreshAutomaticTabName(controller.tab) }
    }

    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {
        guard !isPrivate else { return }
        library.recordVisit(url: url, title: title, typed: typed)
    }

    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {
        guard !isPrivate else { return }
        library.updateTitle(url: url, title: title)
    }

    func tabControllerDidCommitPage(_ controller: TabWebController) {
        guard controller !== peekController else { return }
        privacyStorage?.committed(tab: controller.tab.id, url: controller.webView?.url)
        SiteForgetter.shared.pageOpened(controller.tab.url, isPrivate: isPrivate)
        pageToolsDidCommitPage(controller.tab)
        conveniencesDidCommitPage(controller.tab)
    }

    func tabControllerDidFinishPage(_ controller: TabWebController) {
        guard controller !== peekController else { return }
        pageToolsDidFinishPage(controller.tab)
        conveniencesDidFinishPage(controller.tab)
    }

    func tabController(_ controller: TabWebController, decide request: SitePermissionRequest,
                       in webView: WKWebView) async -> Bool? {
        guard liveWebView(for: controller.tab.id) === webView else { return nil }
        return await privacy.decide(request, in: webView, tab: controller.tab.id)
    }

    func tabController(_ controller: TabWebController, didCreate webView: WKWebView) {
        guard controller !== peekController else { return }
        pageToolsDidCreate(webView, for: controller.tab)
    }

    func tabController(_ controller: TabWebController, willTearDown webView: WKWebView) {
        privacyStorage?.forget(tab: controller.tab.id)
        videoWindowWillTearDown(controller.tab.id)
        pageToolsWillTearDown(webView, for: controller.tab)
        conveniencesWillTearDown(webView, for: controller.tab)
    }
}
