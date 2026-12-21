import BrowserCore
import DesignSystem
import MiniPlayer
import SwiftUI

/// Arc-style vertical tabs: navigation row, address pill, pinned tabs, then today's tabs.
struct SidebarView: View {
    let model: BrowserWindowModel
    /// True when the sidebar is on the left and must leave room for the window's traffic lights.
    let reservesTrafficLights: Bool
    @Environment(\.wispLightweight) private var lightweight
    /// The tab list's width, so a Space switch slides it exactly one width over.
    @State private var spaceListWidth: CGFloat = 228

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                // The toggle sits right after the traffic lights (or at the outer edge on the right), in the same
                // spot as the corner pill's when the sidebar is hidden (`WindowControlsPeek`), so it never jumps.
                if reservesTrafficLights {
                    Spacer().frame(width: SidebarMetrics.toggleLeading - 10)
                    SidebarToggleButton(model: model)
                }
                Spacer(minLength: 0)
                NavButtons(model: model)
                if !reservesTrafficLights { SidebarToggleButton(model: model) }
            }
            .frame(height: SidebarMetrics.navRowHeight)
            .padding(.top, SidebarMetrics.navRowTop)

            let layout = model.settings.settings.polish
            ForEach(layout.sections, id: \.self) { section in
                if section == .tabs || !layout.hiddenSections.contains(section) {
                    sidebarSection(section)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func sidebarSection(_ section: WindowPolish.Section) -> some View {
        switch section {
        case .address: AddressPill(model: model)
        case .extensions: ExtensionsToolbar(model: model, maxPinned: 7).padding(.leading, 4)
        case .favorites: FavoritesGrid(model: model)
        case .tabs:
            ZStack {
                // A new view per Space (its name and tabs). The old one slides out one side as the new one slides
                // in from the other, side by side, with a gust of wind between them.
                VStack(alignment: .leading, spacing: 10) {
                    // Each page gets its own Space and store, so the one sliding out keeps showing its own tabs.
                    SpaceHeader(model: model, space: model.currentSpace)
                    SpaceTabList(model: model, store: model.store)
                }
                .id(model.spaceID)
                .transition(SpaceSlideTransition(model: model, width: spaceListWidth,
                                                 slides: model.motion.allowsAmbientMotion, blurs: !lightweight))
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { spaceListWidth = $0 }
        case .player:
            if let player = model.miniPlayer, player.isShown {
                MiniPlayerView(player: player, style: model.settings.settings.miniPlayerStyle) { style in
                    model.settings.update { $0.miniPlayerStyle = style }
                }
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        case .study: StudySessionIndicator(model: model)
        case .countdown: DueDateCountdown(model: model)
        case .memory:
            if let performance = model.performance, model.settings.settings.memoryBudget != .off {
                MemoryGauge(performance: performance) { model.showAppPage(.settings, pane: .performance) }
            }
        case .controls: controls
        }
    }

    private var controls: some View {
        let layout = model.settings.settings.polish
        return HStack(spacing: 2) {
            ForEach(layout.controls, id: \.self) { control in
                if !layout.hiddenControls.contains(control) {
                    switch control {
                    case .spaces:
                        if model.isPrivate {
                            Label("Private", systemImage: "eyeglasses")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        } else {
                            // With many Spaces and every button showing, the Spaces scroll sideways rather than widening
                            // the row: a row wider than the sidebar widened the whole sidebar, which then sat off-center
                            // and clipped at both edges (the sidebar button slid under the traffic lights).
                            ViewThatFits(in: .horizontal) {
                                SpaceSwitcher(model: model)
                                ScrollView(.horizontal, showsIndicators: false) { SpaceSwitcher(model: model) }
                                    // A soft trailing fade says there's more, instead of an icon cut in half.
                                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.8),
                                                                 .init(color: .clear, location: 1)],
                                                         startPoint: .leading, endPoint: .trailing))
                            }
                        }
                        Spacer(minLength: 4)
                    case .audio: SoundMixerButton(model: model)
                    case .downloads: DownloadsButton(model: model)
                    case .vpn: if !model.vpnButtonInSideAppsBar { VPNButton(model: model) }
                    case .tools: ToolsMenuButton(model: model)
                    }
                }
            }
        }
    }
}

/// Where the sidebar's top row sits, shared with `WindowControlsPeek` so the sidebar button stays put when the sidebar hides.
enum SidebarMetrics {
    /// The sidebar button's left edge, just right of the traffic lights.
    static let toggleLeading: CGFloat = 78
    static let navRowTop: CGFloat = 3
    static let navRowHeight: CGFloat = 30
}

/// Shows or hides the sidebar. The same button in the sidebar and in the top strip.
struct SidebarToggleButton: View {
    let model: BrowserWindowModel

    var body: some View {
        let settings = model.settings.settings
        let thing = settings.layout.isSidebar ? "sidebar" : "tab bar"
        IconButton(settings.layout.isSidebar ? WispIcon.sidebar : WispIcon.tabBar,
                   help: settings.shortcuts.hint(model.isZen ? "Exit Zen Mode" : model.isSidebarVisible ? "Hide \(thing)" : "Show \(thing)",
                                                 for: .toggleSidebar)) {
            model.toggleSidebar()
        }
    }
}

/// One Space's pinned and regular tabs. Each Space gets its own instance (and its own selection highlight
/// namespace), so the highlight never jumps between two Spaces' lists while they swap.
private struct SpaceTabList: View {
    let model: BrowserWindowModel
    /// This list's Space's tabs (not `model.store`, which is already the next Space's while this one slides out).
    let store: TabStore
    @Namespace private var selectionNamespace

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                if model.canUseBoards {
                    BoardShortcuts(model: model, space: model.spaceID)
                }
                let pinned = store.listItems(pinned: true)
                let dragged = model.draggedTabIDs
                if !pinned.isEmpty {
                    TabIslands(store: store, pinned: true, enabled: model.settings.settings.polish.islands) { item($0, dragged: dragged) }
                    // A hairline, not a heading: pinned tabs are simply the ones above it. Dropping a tab on it pins it.
                    Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 1)
                        .padding(.horizontal, 10)
                        .frame(height: 15)
                        .contentShape(Rectangle())
                        .tabSectionDropTarget(pinned: true, model: model)
                } else if model.draggingTabID != nil || model.draggingFolderID != nil {
                    PinDropZone()
                        .tabSectionDropTarget(pinned: true, model: model)
                        .padding(.bottom, 6)
                        .transition(.opacity)
                }
                NewTabRow(keys: model.settings.shortcuts.keys(for: .newTab)) { model.presentCommandBar(.newTab) }
                    .tabSectionDropTarget(pinned: false, model: model)
                TabIslands(store: store, pinned: false, enabled: model.settings.settings.polish.islands) { item($0, dragged: dragged) }
            }
            .padding(.bottom, 8)
        }
        .scrollIndicators(.never)
    }

    /// A tab or split pair, or a folder with its tabs (indented under it; only the tab in front shows while
    /// it's collapsed).
    @ViewBuilder
    private func item(_ item: TabListItem, dragged: Set<UUID>) -> some View {
        switch item {
        case .entry(let entry):
            self.entry(entry, dragged: dragged)
        case .folder(let folder, let children):
            VStack(alignment: .leading, spacing: 2) {
                FolderRow(folder: folder, count: children.reduce(0) { $0 + $1.tabIDs.count },
                          isDropTarget: model.folderDropTargetID == folder.id,
                          isRenaming: model.renamingFolderID == folder.id, model: model)
                    .opacity(model.draggingFolderID == folder.id ? 0.45 : 1)
                    .folderDragSource(folder, model: model)
                    .folderDropTarget(folder, model: model)
                let selected = store.selectedID
                let shown = folder.isCollapsed ? children.filter { $0.tabIDs.contains { $0 == selected } } : children
                if !shown.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(shown) { self.entry($0, dragged: dragged) }
                    }
                    .padding(.leading, 14)
                    .background(alignment: .leading) {
                        // A faint guide line ties the tabs to their folder.
                        Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 1)
                            .padding(.leading, 7).padding(.vertical, 4)
                    }
                    // A short drop from under the folder row; sliding the whole height ran over the rows above.
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
            // Tabs leaving a collapsing folder fade inside its bounds, not over the rows moving up below it.
            // (A little slack keeps the light selection pill's shadow.)
            .mask(Rectangle().padding(-3))
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        }
    }

    /// A tab, or a split view pair drawn as one joined row.
    @ViewBuilder
    private func entry(_ entry: TabListEntry, dragged: Set<UUID>) -> some View {
        switch entry {
        case .single(let id):
            if let tab = store.tab(id) {
                SidebarTabItem(tab: tab, isSelected: tab.id == store.selectedID,
                               isMultiSelected: model.isMultiSelected(tab.id),
                               isDragged: dragged.contains(tab.id), namespace: selectionNamespace, model: model)
                    .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                            removal: .opacity.combined(with: .scale(scale: 0.92))))
            }
        case .pair(let split):
            if let left = store.tab(split.left), let right = store.tab(split.right) {
                SplitTabRow(split: split, left: left, right: right, namespace: selectionNamespace, model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }
}

/// Back, forward and reload/stop for the selected tab. Its own view so a page's loading state only
/// redraws these three buttons, not the whole sidebar or tab bar around them.
struct NavButtons: View {
    let model: BrowserWindowModel

    var body: some View {
        let tab = model.selectedTab
        let shortcuts = model.settings.shortcuts
        let loading = tab?.isLoading == true
        IconButton(WispIcon.back, help: shortcuts.hint("Back", for: .back), isEnabled: tab?.canGoBack ?? false) { model.goBack() }
        IconButton(WispIcon.forward, help: shortcuts.hint("Forward", for: .forward), isEnabled: tab?.canGoForward ?? false) { model.goForward() }
        IconButton(loading ? WispIcon.stop : WispIcon.reload,
                   help: loading ? shortcuts.hint("Stop", for: .stop) : shortcuts.hint("Reload", for: .reload),
                   isEnabled: tab?.url != nil) {
            if loading { model.stopLoading() } else { model.reload() }
        }
    }
}

/// One tab's row with its drag and drop handlers, as its own view so SwiftUI can skip the rows whose inputs
/// didn't change. Why: the list re-runs on every tab switch, and re-applying every row's drag/drop closures
/// made switching slower with each tab (PERFORMANCE.md).
private struct SidebarTabItem: View {
    let tab: BrowserTab
    let isSelected: Bool
    let isMultiSelected: Bool
    let isDragged: Bool
    let namespace: Namespace.ID
    let model: BrowserWindowModel

    var body: some View {
        TabRow(tab: tab, isSelected: isSelected, isMultiSelected: isMultiSelected, namespace: namespace, model: model)
            .opacity(isDragged ? 0.45 : 1)
            .tabDragSource(tab, model: model)
            .tabDropTarget(tab, model: model)
    }
}

/// Shows the current site; clicking it edits the address in the command bar (⌘L).
struct AddressPill: View {
    let model: BrowserWindowModel
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tab = model.selectedTab
        Button {
            model.presentCommandBar(.currentTab)
        } label: {
            HStack(spacing: 7) {
                // Secure pages need no badge; only an empty tab (search) or a page that isn't private (no HTTPS) gets one.
                if tab?.url == nil || tab?.url?.scheme != "https" {
                    Image(systemName: tab?.url == nil ? "magnifyingglass" : "lock.slash")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                Text(tab?.displayHost ?? "Search or enter address")
                    .font(.system(size: 13))
                    .foregroundStyle(tab?.url == nil ? .tertiary : .primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 11)
            // Room for the buttons laid over the pill's end (Reader or Translate, then Shields).
            .padding(.trailing, 11 + CGFloat(model.addressPillButtons.count) * 24)
            .frame(height: 32)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                if sage {
                    // Sage: a white field with a hairline, like the design's address pill.
                    shape.fill(WispSage.card(scheme).opacity(hovering ? 1 : 0.85))
                        .overlay(shape.strokeBorder(WispSage.edge(scheme)))
                } else {
                    shape.fill(Color.primary.opacity(hovering ? 0.075 : 0.045))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .wispHelp(model.settings.shortcuts.hint("Edit address", for: .openLocation))
        .overlay(alignment: .trailing) {
            // At rest, just the address (plus Reader or Translate when the page has them). Shields fade in
            // under the pointer, and stay while they're off for this site; their room stays reserved, so the
            // address never shifts. Extensions sit under the pill, to keep it calm.
            HStack(spacing: 0) {
                PageToolButtons(model: model)
                ShieldsButton(model: model, isQuiet: true, isRevealed: hovering)
            }
            .padding(.trailing, 5)
        }
        // Over the whole pill, its buttons included, so moving onto them doesn't hide them.
        .onHover { inside in withMotion(motion) { hovering = inside } }
    }
}

private struct NewTabRow: View {
    var keys: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                WispIconView(.newTab, size: 14)
                    .frame(width: 16)
                Text("New Tab")
                    .font(.system(size: 13))
                Spacer()
                Text(keys ?? "").font(.system(size: 11)).foregroundStyle(.tertiary).opacity(hovering ? 1 : 0)
            }
            .foregroundStyle(hovering ? .secondary : .tertiary)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.045 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// One tab in the sidebar. The selection highlight slides between rows via `matchedGeometryEffect`.
struct TabRow: View {
    let tab: BrowserTab
    let isSelected: Bool
    /// One of several tabs picked with ⌘-click or ⇧-click.
    var isMultiSelected = false
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                MarkedTabIcon(tab: tab, size: 16)
                    .opacity(tab.isLoading && tab.favicon == nil && tab.mark == nil ? 0 : 1)
                if tab.isLoading && tab.favicon == nil && tab.mark == nil {
                    ProgressView().controlSize(.mini)
                }
            }
            .frame(width: 16, height: 16)
            .opacity(tab.isSleeping && !isSelected ? 0.55 : 1)
            // A name the assistant (or you) gave the tab sweeps in; page titles just change.
            BreezeText(tab.displayTitle, animatesChanges: tab.customTitle != nil)
                .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                .foregroundStyle(tab.isSleeping && !isSelected ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .wispHelp(tab.originalTitleIfRenamed ?? "")
            Spacer(minLength: 2)
            ReadingEstimate(tab: tab)
            TabAudioButton(model: model, tab: tab)
            if hovering {
                Button { model.close(tab.id) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .wispHelp(model.settings.shortcuts.hint("Close tab", for: .closeTab))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background { background }
        .contentShape(Rectangle())
        .onTapGesture { model.clickTab(tab.id) }
        .onHover { inside in
            hovering = inside
            if inside, !isSelected { model.warmUpTab(tab.id) }
        }
        .wispContextMenu { TabContextMenu(tab: tab, model: model) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected || isMultiSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { model.select(tab.id) } // VoiceOver "press" (tap gestures don't get it)
    }

    @ViewBuilder
    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if isSelected {
                WispSelectionPill(theme: model.theme)
                    .matchedGeometryEffect(id: "selection", in: namespace)
            } else if isMultiSelected {
                shape.fill(Color.primary.opacity(0.085))
            } else if hovering {
                shape.fill(Color.primary.opacity(0.045))
            }
            if isMultiSelected { MultiSelectRing(cornerRadius: 8) }
        }
    }
}

/// The outline every picked tab gets (on top of the usual fill), so a selection reads at a glance.
struct MultiSelectRing: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.2), lineWidth: 1)
            .transition(.opacity)
    }
}

struct TabContextMenu: View {
    let tab: BrowserTab
    let model: BrowserWindowModel

    var body: some View {
        let targets = model.store.actionTargets(for: tab.id)
        if targets.count > 1 {
            MultiTabContextMenu(ids: targets, model: model)
        } else {
            single
        }
    }

    @ViewBuilder
    private var single: some View {
        Button(tab.isPinned ? "Unpin Tab" : "Pin Tab") { model.togglePin(tab.id) }
        Button("Add to Favorites") { model.addFavorite(tabID: tab.id) }.disabled(tab.url == nil)
        Button("Duplicate Tab") { model.duplicate(tab.id) }
        Button("Sleep Tab") { Task { await model.sleepTab(tab.id, force: true) } }
            .disabled(!model.canSleep(tab.id))
        Button("Copy Link") { model.copyLink(tab.id) }.disabled(tab.url == nil)
        WispMenuDivider()
        Button("Tab icon and color…") { model.everydaySheet = .mark(tab.id) }
        Button("Rename Tab…") { model.startRenaming(tab.id) }
        if model.assistantMode(.tabNames) != .off {
            Button("Rename with Assistant") { model.nameTabWithAssistant(tab.id) }
                .disabled(tab.title.isEmpty || !model.assistantIsAvailable)
        }
        if tab.customTitle != nil {
            Button("Use Page Title") { model.resetTabName(tab.id) }
        }
        WispMenuDivider()
        if model.store.split(containing: tab.id) != nil {
            Button("Swap Split Panes") { model.select(tab.id); model.swapSplit() }
            Button("Exit Split View") { model.exitSplit(tab.id) }
        } else {
            Button("Open in Split View") { model.openInSplit(tab.id) }
                .disabled(tab.id == model.store.selectedID || model.spaceID(containing: tab.id) != model.spaceID)
        }
        AddToFolderMenu(ids: [tab.id], model: model)
        let others = model.spaces.filter { $0.id != model.spaceID(containing: tab.id) }
        if !others.isEmpty {
            WispSubmenu("Move to Space") {
                ForEach(others) { space in
                    Button { model.moveTab(tab.id, toSpace: space.id) } label: {
                        Label(space.name, systemImage: SpaceIconView.menuSymbol(for: space.icon))
                    }
                }
            }
        }
        WispMenuDivider()
        Button("Close Tab") { model.close(tab.id) }
    }
}
