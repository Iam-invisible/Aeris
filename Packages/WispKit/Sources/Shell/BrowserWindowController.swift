import AppKit
import BrowserCore
import MediaControls
import DesignSystem
import SwiftUI

/// One browser window. AppKit owns the window (titlebar, frame, responder chain); SwiftUI draws the chrome.
@MainActor
final class BrowserWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let model: BrowserWindowModel
    var beforeClose: (() -> Void)?
    var onClose: (() -> Void)?

    init(model: BrowserWindowModel, frame: CGRect?) {
        self.model = model
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 640, height: 420)
        window.tabbingMode = .disallowed
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.title = Brand.name
        window.collectionBehavior.insert(.fullScreenPrimary)

        let host = NSHostingView(rootView: BrowserRootView(model: model))
        host.sizingOptions = []
        // We lay out under the transparent titlebar ourselves (BrowserRootView reserves room for the
        // traffic lights), so SwiftUI shouldn't apply titlebar safe-area insets to anything, including the web view.
        host.safeAreaRegions = []
        window.contentView = host

        if let frame, frame.width >= 640, frame.height >= 420 {
            window.setFrame(frame, display: false)
        } else {
            window.center()
        }
        super.init(window: window)
        window.delegate = self
        model.hostWindow = window
        observeTitle()
        observeHandoff()
        observeWindowControls()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Handoff

    /// The page offered to your iPhone or iPad, while there is one.
    private var handoffActivity: NSUserActivity?

    /// Offers the selected page to your other devices with Handoff (it shows in their app switcher and Dock),
    /// using the system's web browsing activity: no account or server of Wisp's. Never for private windows, and
    /// only for http(s) pages. Off with Settings ▸ General ▸ Handoff.
    private func observeHandoff() {
        let page: (url: URL, title: String)? = withObservationTracking {
            guard model.settings.settings.handoff, !model.isPrivate, !model.isLockedOut, let tab = model.selectedTab, let url = tab.url,
                  ["http", "https"].contains(url.scheme?.lowercased()) else { return nil }
            return (url, tab.displayTitle)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeHandoff() }
        }
        guard let page else {
            handoffActivity?.invalidate()
            handoffActivity = nil
            window?.userActivity = nil
            return
        }
        if handoffActivity == nil {
            let activity = NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = false
            activity.isEligibleForPublicIndexing = false
            handoffActivity = activity
            window?.userActivity = activity
        }
        handoffActivity?.webpageURL = page.url
        handoffActivity?.title = page.title
        if window?.isKeyWindow == true { handoffActivity?.becomeCurrent() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        handoffActivity?.becomeCurrent()
    }

    // MARK: Window buttons

    /// Whether the close, minimize and zoom buttons are shown (nil before the first pass).
    private var windowControlsShown: Bool?

    /// Shows the window buttons only where they have room (a left sidebar, a top tab bar) or while the pointer
    /// is in the top-left corner (`WindowControlsPeek`); otherwise they'd sit over the page. Always shown in
    /// full screen, where macOS keeps them in the menu bar it slides down.
    private func observeWindowControls() {
        let visible = withObservationTracking { model.windowControlsVisible } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeWindowControls() }
        }
        setWindowControls(visible: visible)
    }

    private func setWindowControls(visible: Bool) {
        guard let window else { return }
        let show = visible || window.styleMask.contains(.fullScreen)
        guard show != windowControlsShown else { return }
        let animated = windowControlsShown != nil && model.motion.animation != nil
        windowControlsShown = show
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton]
            .compactMap { window.standardWindowButton($0) }
        let duration = 0.16
        for button in buttons {
            if show { button.isHidden = false }
            if animated {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = duration
                    button.animator().alphaValue = show ? 1 : 0
                }
            } else {
                button.alphaValue = show ? 1 : 0
            }
        }
        guard !show else { return }
        // Hidden, not just transparent, so an invisible button can't be clicked.
        Task { @MainActor [weak self] in
            if animated { try? await Task.sleep(for: .seconds(duration)) }
            guard let self, self.windowControlsShown == false else { return }
            for button in buttons { button.isHidden = true }
        }
    }

    func windowWillEnterFullScreen(_ notification: Notification) { model.isFullScreen = true }
    func windowDidEnterFullScreen(_ notification: Notification) { setWindowControls(visible: model.windowControlsVisible) }
    func windowDidExitFullScreen(_ notification: Notification) {
        model.isFullScreen = false
        setWindowControls(visible: model.windowControlsVisible)
    }

    /// Keeps the (hidden) window title in sync for Mission Control and the Window menu.
    private func observeTitle() {
        withObservationTracking {
            if let cover = model.panicCover {
                // Mission Control and the Window menu name the calm page too.
                window?.title = cover.page.title
                return
            }
            if model.isLockedOut {
                // Mission Control and the Window menu don't name a hidden page.
                window?.title = model.isPrivate ? "Private window" : (model.currentSpace?.name ?? Brand.name)
                return
            }
            if model.isDisposable {
                window?.title = "Temporary identity"
                return
            }
            let title = model.selectedTab?.displayTitle ?? Brand.name
            window?.title = model.isPrivate ? "\(title) — Private" : title
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeTitle() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        beforeClose?()
        model.tearDownAll()
        onClose?()
    }

    // MARK: Menu actions (reached through the responder chain)

    @objc func newTab(_ sender: Any?) { model.presentCommandBar(.newTab) }
    @objc func openLocation(_ sender: Any?) { model.presentCommandBar(.currentTab) }
    @objc func closeTab(_ sender: Any?) { model.closeSelectedTab() }
    @objc func reopenClosedTab(_ sender: Any?) { model.reopenClosedTab() }
    @objc func printPage(_ sender: Any?) { model.printPage() }
    @objc func copyPageLink(_ sender: Any?) { model.copyLink() }
    @objc func showFind(_ sender: Any?) { model.showFind() }
    @objc func findNext(_ sender: Any?) { model.findNext() }
    @objc func findPrevious(_ sender: Any?) { model.findNext(backward: true) }
    @objc func toggleWispSidebar(_ sender: Any?) { model.toggleSidebar() }
    @objc func reloadPage(_ sender: Any?) { model.reload() }
    @objc func reloadIgnoringCache(_ sender: Any?) { model.reloadFromOrigin() }
    @objc func stopLoadingPage(_ sender: Any?) { model.stopLoading() }
    @objc func zoomInPage(_ sender: Any?) { model.zoom(1) }
    @objc func zoomOutPage(_ sender: Any?) { model.zoom(-1) }
    @objc func actualSizePage(_ sender: Any?) { model.zoom(0) }
    @objc func goBackInTab(_ sender: Any?) { model.goBack() }
    @objc func goForwardInTab(_ sender: Any?) { model.goForward() }
    @objc func showNextTab(_ sender: Any?) { model.selectAdjacent(1) }
    @objc func showPreviousTab(_ sender: Any?) { model.selectAdjacent(-1) }
    @objc func selectTabByNumber(_ sender: NSMenuItem) { model.selectNumber(sender.tag) }
    @objc func toggleBookmark(_ sender: Any?) { model.toggleBookmark() }
    @objc func newSpace(_ sender: Any?) { model.beginNewSpace() }
    @objc func editSpace(_ sender: Any?) { model.beginEditSpace() }
    @objc func deleteSpace(_ sender: Any?) { model.requestDeleteSpace() }
    @objc func showNextSpace(_ sender: Any?) { model.switchSpace(offset: 1) }
    @objc func showPreviousSpace(_ sender: Any?) { model.switchSpace(offset: -1) }
    @objc func selectSpaceByNumber(_ sender: NSMenuItem) { model.switchSpace(number: sender.tag) }
    @objc func showTabOverview(_ sender: Any?) { model.toggleOverview() }
    @objc func newTabFolder(_ sender: Any?) { model.newFolderFromMenu() }
    @objc func swapSplitPanes(_ sender: Any?) { model.swapSplit() }
    @objc func exitSplitView(_ sender: Any?) { model.exitSplit() }
    @objc func showRewind(_ sender: Any?) { model.showRewind() }
    @objc func showArchivedTabs(_ sender: Any?) { if model.tabArchive != nil { model.showAppPage(.archive) } }
    @objc func addPageToFavorites(_ sender: Any?) {
        if let id = model.store.selectedID { model.addFavorite(tabID: id) }
    }

    @objc func toggleReader(_ sender: Any?) { model.toggleReader() }
    @objc func toggleTranslation(_ sender: Any?) {
        switch model.selectedTranslationState {
        case .idle, .failed: model.translatePage()
        case .preparing, .translating, .translated: model.showOriginalPage()
        }
    }
    @objc func setDarkPagesMode(_ sender: NSMenuItem) {
        let modes = DarkPagesMode.allCases
        if modes.indices.contains(sender.tag) { model.setDarkPages(modes[sender.tag]) }
    }
    @objc func toggleDarkModeForSite(_ sender: Any?) { model.toggleDarkModeForSelectedSite() }
    @objc func toggleMuteTab(_ sender: Any?) { if let tab = model.selectedTab { model.toggleMute(tab) } }
    @objc func togglePictureInPicture(_ sender: Any?) { model.togglePictureInPicture() }
    @objc func showSoundMixer(_ sender: Any?) { model.showsSoundMixer = true }
    @objc func toggleToolsMenu(_ sender: Any?) { model.toggleToolsMenu() }
    @objc func screenshotArea(_ sender: Any?) { model.takeScreenshot(.area) }
    @objc func screenshotVisibleArea(_ sender: Any?) { model.takeScreenshot(.visible) }
    @objc func screenshotFullPage(_ sender: Any?) { model.takeScreenshot(.fullPage) }
    @objc func toggleNotes(_ sender: Any?) { model.toggleSidePanel(.notes) }
    @objc func toggleDiscreetNotes(_ sender: Any?) { model.toggleDiscreet(.notes) }
    @objc func toggleDiscreetChat(_ sender: Any?) { model.toggleDiscreet(.assistant) }
    @objc func toggleSideAppsBar(_ sender: Any?) { model.toggleSideAppsBar() }
    @objc func addPageToSideApps(_ sender: Any?) { model.addSelectedTabToSideApps() }
    @objc func addSelectionToNote(_ sender: Any?) { model.addSelectionToNote() }
    @objc func toggleBoost(_ sender: Any?) { model.toggleSidePanel(.boost) }
    @objc func toggleFocus(_ sender: Any?) { model.toggleFocus() }
    @objc func makeWebApp(_ sender: Any?) { model.makeWebApp() }
    @objc func toggleAssistant(_ sender: Any?) { model.toggleAssistant() }
    @objc func summarizePage(_ sender: Any?) { model.summarizeSelectedPage() }
    @objc func tidyTabs(_ sender: Any?) { model.showsTidyTabs = true }
    @objc func compareTabs(_ sender: Any?) { model.showsCompareTabs = true }
    @objc func watchPartOfPage(_ sender: Any?) { model.watchPartOfPage() }
    @objc func showDownloads(_ sender: Any?) { model.showsDownloads.toggle() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if let study = validateStudyItem(menuItem) { return study }
        if let helper = validateConvenienceItem(menuItem) { return helper }
        let tab = model.selectedTab
        if let feature = Self.feature(for: menuItem.action) {
            let enabled = model.isEnabled(feature)
            menuItem.isHidden = !enabled
            guard enabled else { return false }
        }
        switch menuItem.action {
        case #selector(scheduleFile(_:)), #selector(exportWorkspace(_:)), #selector(importWorkspace(_:)):
            return model.canUseBoards
        case #selector(renameCurrent(_:)), #selector(decorateCurrent(_:)), #selector(pinCurrent(_:)),
             #selector(duplicateCurrent(_:)), #selector(copySelectedList(_:)), #selector(copySelectedMarkdown(_:)):
            return tab != nil && !model.isLockedOut && model.panicCover == nil
        case #selector(toggleReader(_:)):
            menuItem.title = model.isReaderOpen ? "Hide Reader" : "Show Reader"
            return model.isReaderOpen || tab?.isReaderAvailable == true
        case #selector(toggleTranslation(_:)):
            switch model.selectedTranslationState {
            case .preparing, .translating, .translated:
                menuItem.title = "Show Original"
                return true
            case .idle, .failed:
                menuItem.title = "Translate Page"
                return model.canTranslateSelectedPage
            }
        case #selector(setDarkPagesMode(_:)):
            let modes = DarkPagesMode.allCases
            menuItem.state = modes.indices.contains(menuItem.tag) && modes[menuItem.tag] == model.settings.settings.darkPages
                ? .on : .off
            return true
        case #selector(toggleDarkModeForSite(_:)):
            if let site = model.selectedDarkModeSite {
                menuItem.title = model.isDarkModeOffForSelectedSite ? "Turn On for \(site)" : "Turn Off for \(site)"
            } else {
                menuItem.title = "Turn Off on This Site"
            }
            return model.selectedDarkModeSite != nil && model.settings.settings.darkPages != .off
        case #selector(toggleMuteTab(_:)):
            menuItem.title = tab?.isMuted == true ? "Unmute Tab" : "Mute Tab"
            menuItem.isHidden = !TabAudio.isSupported
            return TabAudio.isSupported && tab != nil
        case #selector(toggleNotes(_:)):
            menuItem.title = model.sidePanel == .notes ? "Hide Notes" : "Show Notes"
            return !model.isPrivate
        case #selector(toggleDiscreetNotes(_:)):
            menuItem.state = model.discreetPanel == .notes ? .on : .off
            return !model.isPrivate
        case #selector(toggleDiscreetChat(_:)):
            menuItem.state = model.discreetPanel == .assistant ? .on : .off
            return true
        case #selector(toggleSideAppsBar(_:)):
            menuItem.title = model.showsSideAppsBar ? "Hide Side Apps Bar" : "Show Side Apps Bar"
            return model.hasSideApps
        case #selector(addPageToSideApps(_:)):
            return model.hasSideApps && tab?.url?.host() != nil
        case #selector(addSelectionToNote(_:)):
            return !model.isPrivate && tab?.url != nil
        case #selector(toggleBoost(_:)):
            menuItem.title = model.sidePanel == .boost ? "Hide Boost" : "Boost This Site…"
            return !model.isPrivate && model.boostSite != nil
        case #selector(toggleFocus(_:)):
            menuItem.title = model.isFocusing ? "End Focus" : "Focus"
            return true
        case #selector(toggleAssistant(_:)):
            menuItem.title = model.sidePanel == .assistant ? "Hide Assistant" : "Show Assistant"
            return model.sidePanel == .assistant || model.assistantMode(.pageQuestions) != .off
                || model.assistantMode(.pageSummaries) != .off
        case #selector(summarizePage(_:)):
            return model.assistantMode(.pageSummaries) != .off
                && ["http", "https"].contains(tab?.url?.scheme?.lowercased())
        case #selector(tidyTabs(_:)):
            return model.assistantMode(.tidyTabs) != .off && model.store.tabs.filter { !$0.isPinned }.count > 1
        case #selector(compareTabs(_:)):
            menuItem.isHidden = model.assistantMode(.compareTabs) == .off
            return model.assistantMode(.compareTabs) != .off && model.compareCandidates.count >= ComparisonTable.minTabs
        case #selector(watchPartOfPage(_:)):
            menuItem.title = model.isPickingWatch ? "Cancel Watching" : "Watch Part of Page…"
            return model.canWatchSelectedPage
        case #selector(showDownloads(_:)):
            menuItem.title = model.showsDownloads ? "Hide Downloads" : "Downloads"
            return true
        case #selector(makeWebApp(_:)):
            return !model.isPrivate && ["http", "https"].contains(tab?.url?.scheme?.lowercased())
        case #selector(togglePictureInPicture(_:)), #selector(screenshotArea(_:)),
             #selector(screenshotVisibleArea(_:)), #selector(screenshotFullPage(_:)):
            return tab?.url != nil && tab.map { model.liveWebView(for: $0.id) != nil } == true
        default: break
        }
        switch menuItem.action {
        case #selector(goBackInTab(_:)): return tab?.canGoBack ?? false
        case #selector(goForwardInTab(_:)): return tab?.canGoForward ?? false
        case #selector(reopenClosedTab(_:)): return model.store.hasClosedTabs
        case #selector(reloadPage(_:)), #selector(reloadIgnoringCache(_:)), #selector(printPage(_:)),
             #selector(copyPageLink(_:)), #selector(showFind(_:)), #selector(zoomInPage(_:)),
             #selector(zoomOutPage(_:)), #selector(actualSizePage(_:)):
            return tab?.url != nil
        case #selector(stopLoadingPage(_:)): return tab?.isLoading ?? false
        case #selector(toggleBookmark(_:)):
            menuItem.title = model.isSelectedPageBookmarked ? "Remove Bookmark" : "Bookmark This Page"
            return tab?.url != nil
        case #selector(addPageToFavorites(_:)):
            return tab?.url != nil && !(model.library.bookmark(for: tab?.url)?.isFavorite ?? false)
        case #selector(findNext(_:)), #selector(findPrevious(_:)): return !model.find.query.isEmpty
        case #selector(showTabOverview(_:)):
            menuItem.title = model.showsOverview ? "Hide All Tabs" : "Show All Tabs"
            return !model.store.tabs.isEmpty
        case #selector(swapSplitPanes(_:)), #selector(exitSplitView(_:)): return model.store.selectedSplit != nil
        case #selector(openStudentDesk(_:)), #selector(openCanvas(_:)), #selector(openLiveTabs(_:)): return model.canUseBoards
        case #selector(sendToCanvas(_:)): return model.boardSource != nil
        case #selector(pinLiveTab(_:)): return model.canPickLiveTab
        case #selector(showArchivedTabs(_:)): return !model.isPrivate
        case #selector(showRewind(_:)): return model.canRewind
        case #selector(newSpace(_:)): return !model.isPrivate
        case #selector(editSpace(_:)): return model.currentSpace != nil
        case #selector(deleteSpace(_:)): return model.spaces.count > 1
        case #selector(showNextSpace(_:)), #selector(showPreviousSpace(_:)): return model.spaces.count > 1
        case #selector(selectSpaceByNumber(_:)):
            let spaces = model.spaces
            let index = menuItem.tag - 1
            menuItem.isHidden = !spaces.indices.contains(index) && index > 0
            guard spaces.indices.contains(index) else { return false }
            menuItem.title = spaces[index].name
            menuItem.state = spaces[index].id == model.spaceID ? .on : .off
            return true
        case #selector(toggleZenMode(_:)):
            menuItem.state = model.isZen ? .on : .off
            return !model.isFocusing && !model.isLockedOut
        case #selector(toggleWispSidebar(_:)):
            if model.isZen { menuItem.title = "Exit Zen Mode"; return true }
            menuItem.title = model.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar"
            if !model.settings.settings.layout.isSidebar {
                menuItem.title = model.isSidebarVisible ? "Hide Tab Bar" : "Show Tab Bar"
            }
            return true
        default: return true
        }
    }

    /// Which Settings ▸ Tools switch a menu item belongs to.
    private static func feature(for action: Selector?) -> BrowserFeature? {
        switch action {
        case #selector(toggleReader(_:)): .reader
        case #selector(toggleTranslation(_:)): .translate
        case #selector(setDarkPagesMode(_:)), #selector(toggleDarkModeForSite(_:)): .darkMode
        case #selector(toggleMuteTab(_:)), #selector(togglePictureInPicture(_:)), #selector(showSoundMixer(_:)): .media
        case #selector(screenshotArea(_:)), #selector(screenshotVisibleArea(_:)), #selector(screenshotFullPage(_:)): .screenshots
        case #selector(toggleNotes(_:)), #selector(toggleDiscreetNotes(_:)), #selector(addSelectionToNote(_:)): .notes
        case #selector(toggleSideAppsBar(_:)), #selector(addPageToSideApps(_:)): .sideApps
        case #selector(toggleBoost(_:)): .boosts
        case #selector(toggleFocus(_:)): .focus
        case #selector(makeWebApp(_:)): .webApps
        case #selector(toggleAssistant(_:)), #selector(toggleDiscreetChat(_:)), #selector(summarizePage(_:)), #selector(tidyTabs(_:)),
             #selector(compareTabs(_:)): .assistant
        case #selector(watchPartOfPage(_:)): .pageWatch
        default: nil
        }
    }
}
