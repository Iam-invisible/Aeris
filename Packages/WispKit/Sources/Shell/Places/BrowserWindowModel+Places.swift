import AppKit
import BrowserCore
import DesignSystem
import WebEngine

/// Places in a window: which place the current Space is, the paper it's drawn on, running any tool by name, and
/// remembering which tools, suggestions and hints the user has met (so nothing nags twice).
extension BrowserWindowModel {
    /// The current Space's place. Private windows are always Everyday.
    var place: SpacePlace { isPrivate ? .everyday : currentSpace?.place ?? .everyday }

    /// The paper behind the window, or nil for the classic glass look (turned off in Settings, or private windows).
    var paper: WispPaper? {
        guard !isPrivate, settings.settings.placeLooks else { return nil }
        return WispPaper(place: place, spaceColor: currentSpace?.color ?? .breeze)
    }

    // MARK: Discovery state

    var discovery: DiscoveryState { settings.settings.discovery }

    /// Private windows read what's been learned but never add to it.
    func recordDiscovery(_ change: (inout DiscoveryState) -> Void) {
        guard !isPrivate else { return }
        settings.update { change(&$0.discovery) }
    }

    /// A web page is showing (not the start page, Settings or another of Wisp's own pages).
    var hasPageInFront: Bool { selectedTab?.url != nil && appPage == nil }

    /// Whether a tool can run here, or what's in its way. Nil when it can't be had in this window at all: a private
    /// window, or an assistant tool before macOS 26 (as in setup, it isn't offered).
    func status(of tool: WispTool) -> ToolStatus? {
        if isPrivate, !tool.worksInPrivateWindows { return nil }
        guard settings.settings.isOn(tool) else {
            if tool.requiredFeatures.contains(.assistant) {
                guard #available(macOS 26, *) else { return nil }
            }
            return .off
        }
        return tool.needsPage && !hasPageInFront ? .needsPage : .ready
    }

    func isAvailable(_ tool: WispTool) -> Bool { status(of: tool) == .ready }

    // MARK: Turning a tool on

    /// Turns on a tool found in search, then opens it, so finding it is all it takes. One that needs a page waits
    /// for one.
    func turnOn(_ tool: WispTool) {
        let name = tool.requiredFeatures.first { !isEnabled($0) }?.displayName ?? tool.title
        settings.update { $0.turnOn(tool) }
        guard isAvailable(tool) else { return }
        showPageToolNote("Turned on \(name)")
        // A moment later: features set themselves up from the settings change (AppController.observePageFeatures),
        // in a task queued before this one.
        Task {
            switch tool {
            // It switches the VPN for the whole Mac, so turning on the feature only shows where it lives.
            case .vpn: showAppPage(.settings, pane: .privacy)
            // Already dark from an earlier choice: running the tool would make this site bright.
            case .darkPages where darkPagesAreShowing: break
            default: perform(tool)
            }
        }
    }

    /// Facts about the page in front, for `ToolSuggester`.
    func pageFacts(for tab: BrowserTab) -> PageFacts {
        PageFacts(url: tab.url, title: tab.title, isArticle: tab.isReaderAvailable,
                  openTabURLs: store.regularTabs.compactMap(\.url))
    }

    // MARK: Running a tool

    /// Runs a tool the way its menu item would, and remembers that the user has found it.
    func perform(_ tool: WispTool) {
        if commandBar.isPresented { dismissCommandBar() }
        recordDiscovery { $0.markUsed(tool) }
        switch tool {
        case .quizMe: quizMe()
        case .reviewCards: startReview()
        case .lectureNotes: toggleLectureNotes()
        case .studySession: if studyTools?.isStudying == false { studyTools?.start() }
        case .summarize: summarizeSelectedPage()
        case .askAssistant: toggleAssistant()
        case .reader: toggleReader()
        case .translate: translatePage()
        case .darkPages: toggleDarkPages()
        case .screenshot: takeScreenshot(.area)
        case .pageWatch: watchPartOfPage()
        case .boosts, .calmPresets: toggleSidePanel(.boost)
        case .notes: toggleSidePanel(.notes)
        case .discreetChat: toggleDiscreet(.assistant)
        case .discreetNotes: toggleDiscreet(.notes)
        case .webApp: makeWebApp()
        case .sideApp: addSelectedTabToSideApps()
        case .splitView: splitWithRecentTab()
        case .compareTabs: showsCompareTabs = true
        case .tidyTabs: showsTidyTabs = true
        case .newTabFolder: newFolderFromMenu()
        case .newSpace: beginNewSpace()
        case .tabOverview: toggleOverview()
        case .archivedTabs: if tabArchive != nil { showAppPage(.archive) }
        case .rewind: showRewind()
        case .focus: toggleFocus()
        case .siteLimits: showSettings(for: .focus)
        case .miniPlayer: showSettings(for: .miniPlayer)
        case .soundMixer: showsSoundMixer = true
        case .pictureInPicture: togglePictureInPicture()
        case .shields, .privacyCard: showAppPage(.settings, pane: .privacy)
        case .cleanUp: showAppPage(.cleaner)
        case .panic: togglePanic()
        case .vpn: if let vpn { vpn.toggle() } else { showAppPage(.settings, pane: .privacy) }
        case .webInspector:
            if selectedController?.webView?.showWebInspector() != true {
                showPageToolNote("Right-click the page and choose Inspect Element")
            }
        case .hardReload: reloadFromOrigin()
        case .copyMarkdownLink: copyMarkdownLink()
        case .history: showAppPage(.history)
        case .downloads: showsDownloads = true
        case .activityMonitor: showAppPage(.activity)
        case .settings: showAppPage(.settings)
        case .mods: showAppPage(.mods)
        case .citePage: citeSelectedPage()
        case .dueDates: findDueDatesOnSelectedPage()
        case .highlights: showHighlightsInNotes()
        case .newIdeas: showNewIdeas()
        }
    }

    /// Opens the page in front next to the tab you used before it.
    private func splitWithRecentTab() {
        guard let current = store.selectedID else { return }
        let other = store.recentOrder.first { candidate in
            candidate != current && store.tabs.contains { $0.id == candidate }
        }
            ?? store.regularTabs.first { $0.id != current }?.id
        if let other { openInSplit(other) } else { showPageToolNote("Open another tab to see two at once") }
    }

    private func copyMarkdownLink() {
        guard let tab = selectedTab, let url = tab.url else { return }
        let title = tab.displayTitle.replacingOccurrences(of: "]", with: "\\]")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("[\(title)](\(url.absoluteString))", forType: .string)
        showPageToolNote("Copied as a Markdown link")
    }
}

extension BrowserWindowModel {
    /// What a first-use hint needs to know about this window right now.
    func hintContext(onStartPage: Bool) -> HintContext {
        let tab = selectedTab
        return HintContext(launches: discovery.launches,
                           daysSinceFirstLaunch: discovery.daysSinceFirstLaunch(at: .now),
                           openTabs: store.regularTabs.count,
                           spaceCount: spaces.count,
                           isOnStartPage: onStartPage,
                           isOnWebPage: !onStartPage && tab?.url != nil && appPage == nil,
                           isOnArticle: !onStartPage && tab?.isReaderAvailable == true,
                           enabledFeatures: Set(BrowserFeature.allCases.filter(isEnabled)),
                           place: place)
    }
}

extension BrowserWindowModel {
    /// Tool rows for what's typed in the command bar, ordered for the current place; nil when none match.
    /// "/" (or ">") alone lists every tool, grouped; words need two letters and add at most two rows. Tools that are
    /// off are listed too, offering to turn on.
    func toolSuggestionRows() -> [CommandSuggestion]? {
        let text = commandBar.effectiveText
        let slash = ToolSearch.isToolQuery(text)
        let found = ToolSearch.rows(text, in: ToolSearch.ordered(for: place), status: status(of:))
        guard !found.isEmpty else { return slash ? [] : nil }
        if slash { recordDiscovery { $0.dismiss(FirstUseHint.commandBarTools.id) } }
        return found.map { .tool($0.tool, $0.status) }
    }
}
