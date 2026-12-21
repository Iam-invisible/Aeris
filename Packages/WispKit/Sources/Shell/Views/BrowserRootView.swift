import BrowserCore
import DesignSystem
import PageTranslation
import SwiftUI

/// The whole window: tinted backdrop, the chosen tab layout, and floating overlays.
struct BrowserRootView: View {
    let model: BrowserWindowModel

    var body: some View {
        let settings = model.settings.settings
        ZStack {
            WindowBackdrop(theme: model.theme)
                .overlay { PageChromeTint(model: model) }
            if let translation = model.translation {
                // Zero-size: hands Apple's translation session to the window's page translation.
                PageTranslationHost(model: translation)
            }
            Group {
                if model.isFocusing {
                    FocusLayout(model: model)
                        .transition(.opacity)
                } else {
                    layout(settings)
                        .overlay(alignment: .topLeading) {
                            // Not while the compact sidebar shows its own window buttons in that corner.
                            if !model.windowControlsHaveRoom, !(model.stripDrawsWindowButtons && model.isSidebarVisible && !model.isZen) {
                                WindowControlsPeek(model: model)
                            }
                        }
                }
            }
            // Under the panic cover, screen readers mustn't read out the hidden tabs either.
            .accessibilityHidden(model.panicCover != nil || model.isLockedOut)
            if model.commandBar.isPresented, !model.commandBarIsInline {
                CommandBarOverlay(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                    .zIndex(10)
            }
            if let peek = model.peekTab {
                PeekOverlay(model: model, tab: peek)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    .zIndex(8)
            }
            if model.showsOverview {
                TabOverviewOverlay(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 1.03)))
                    .zIndex(9)
            }
            if model.showsSwitcherOverlay, let switcher = model.switcher {
                TabSwitcherOverlay(model: model, switcher: switcher)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(11)
            }
            // Where Proton VPN connected, sliding down from the top for a few seconds.
            VPNConnectionCard(model: model)
                .allowsHitTesting(model.vpn?.announcement != nil)
                .zIndex(12)
            if model.isLockedOut {
                LockCoverView(model: model)
                    .transition(.opacity)
                    .zIndex(49)
                    .onAppear { model.coverForLock() }
            }
            if let cover = model.panicCover {
                // Over everything, sidebar included; the tabs underneath stay as they were.
                PanicCoverView(model: model, cover: cover)
                    .transition(.opacity)
                    .zIndex(50)
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { HiddenControlAnchor(model: model) }
        .overlay { ExplainCardAnchor(model: model) }
        .overlay { IdeaCardAnchor(model: model) }
        .overlay(alignment: .topLeading) { ToolsMenuCornerAnchor(model: model) }
        .wispSheet(item: Binding(get: { model.everydaySheet }, set: { model.everydaySheet = $0 })) { sheet in
            EverydayPanel(model: model, sheet: sheet)
        }
        .wispSheet(item: Binding(get: { model.spaceEditor }, set: { model.spaceEditor = $0 })) { editor in
            SpaceEditorSheet(editor: editor, onCancel: { model.spaceEditor = nil }) { edited in
                model.spaceEditor = edited
                model.commitSpaceEditor()
            }
        }
        .wispSheet(isPresented: Binding(get: { model.showsTidyTabs && model.assistantMode(.tidyTabs) != .off },
                                        set: { model.showsTidyTabs = $0 })) {
            TidyTabsSheet(model: model)
        }
        .wispSheet(isPresented: Binding(get: { model.showsCompareTabs && model.assistantMode(.compareTabs) != .off },
                                        set: { model.showsCompareTabs = $0 })) {
            CompareTabsSheet(model: model)
        }
        .modifier(ResearchSheets(model: model))
        .modifier(RenameTabAlert(model: model))
        .wispSheet(isPresented: Binding(get: { model.isConfirmingExtensionInstall },
                                        set: { if !$0 { model.cancelExtensionInstall() } })) {
            if case .confirming(let prepared, let isFirst) = model.extensionInstall {
                ExtensionInstallSheet(model: model, prepared: prepared, isFirst: isFirst)
            }
        }
        .wispSheet(item: Binding(get: { model.webAppDraft }, set: { if $0 == nil { model.webAppDraft = nil } })) { draft in
            WebAppSheet(model: model, draft: draft)
        }
        .wispSheet(isPresented: Binding(get: { model.extensionInstallError != nil },
                                        set: { if !$0 { model.extensionInstall = nil } })) {
            WispDialog("Couldn't add the extension", message: model.extensionInstallError) {
                Button("OK") { model.extensionInstall = nil }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        // Wisp's controls, sheets, alerts, pop-ups and tooltips for everything above.
        .wispControls()
        .environment(\.wispLightweight, model.lightweight)
        .environment(\.wispMotion, model.motion)
        .environment(\.wispPaper, model.paper)
        .environment(\.wispSage, model.isSage)
        // One ink accent for every Space (selection, links, the loading line), except Sage, Wisp's look, whose
        // deep sage accent runs through everything in the window (DECISIONS.md "Sage everywhere").
        .tint(model.isSage ? WispSage.accent : WispPalette.accent)
        .preferredColorScheme(model.isPrivate ? .dark : nil)
    }

    private static let gap: CGFloat = 8

    @ViewBuilder
    private func layout(_ settings: BrowserSettings) -> some View {
        let barVisible = model.isSidebarVisible && !model.isZen
        // Borderless: the page reaches the window's edges.
        let gap = settings.borderless || model.isZen ? 0 : Self.gap
        switch settings.layout {
        case .sidebarLeft:
            HStack(spacing: 0) {
                if barVisible {
                    PinnedSidebar(model: model, edge: .leading)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                ContentColumn(model: model,
                              insets: EdgeInsets(top: gap, leading: barVisible ? 0 : gap,
                                                 bottom: gap, trailing: gap))
            }
            .overlay(alignment: .leading) {
                if !barVisible { SidebarPeek(model: model, edge: .leading, width: model.shownSidebarWidth) }
            }
        case .sidebarRight:
            HStack(spacing: 0) {
                ContentColumn(model: model,
                              insets: EdgeInsets(top: gap, leading: gap, bottom: gap,
                                                 trailing: barVisible ? 0 : gap))
                if barVisible {
                    PinnedSidebar(model: model, edge: .trailing)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .overlay(alignment: .trailing) {
                if !barVisible { SidebarPeek(model: model, edge: .trailing, width: model.shownSidebarWidth) }
            }
        case .compactTop:
            VStack(spacing: 0) {
                if barVisible {
                    CompactTabBar(model: model, reservesTrafficLights: true)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                ContentColumn(model: model,
                              insets: EdgeInsets(top: barVisible ? 0 : gap, leading: gap, bottom: gap,
                                                 trailing: gap))
            }
            .overlay(alignment: .top) {
                if !barVisible { CompactBarPeek(model: model, edge: .top) }
            }
        case .compactBottom:
            VStack(spacing: 0) {
                ContentColumn(model: model,
                              insets: EdgeInsets(top: gap, leading: gap, bottom: barVisible ? 0 : gap,
                                                 trailing: gap))
                if barVisible {
                    CompactTabBar(model: model, reservesTrafficLights: false)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) {
                if !barVisible { CompactBarPeek(model: model, edge: .bottom) }
            }
        }
    }
}

/// The sidebar shown beside the page: the full one with its resize strip on the page side, or the compact strip
/// (fixed width, nothing to drag).
private struct PinnedSidebar: View {
    let model: BrowserWindowModel
    /// The window side the sidebar is on.
    let edge: HorizontalEdge

    var body: some View {
        if model.isSidebarCompact {
            CompactSidebarView(model: model)
        } else {
            SidebarView(model: model, reservesTrafficLights: edge == .leading)
                .modifier(ReadingWidth(model: model))
                .overlay(alignment: edge == .leading ? .trailing : .leading) {
                    SidebarResizeHandle(model: model, sidebarEdge: edge)
                }
        }
    }
}

/// The page card (and a side panel), reaching the window's edges but for a thin margin. There's no title bar:
/// the window buttons show in the top-left corner on hover (`WindowControlsPeek`).
///
/// Side apps sit on the window's far edge, opposite the sidebar: their bar hugs the edge and the open app's panel
/// docks between it and the page.
struct ContentColumn: View {
    private static let panelGap: CGFloat = 8
    let model: BrowserWindowModel
    let insets: EdgeInsets

    var body: some View {
        let edge: HorizontalEdge = model.settings.settings.layout == .sidebarRight ? .leading : .trailing
        let showsBar = !model.isZen && model.showsSideAppsBar
        HStack(spacing: 0) {
            if showsBar, edge == .leading { bar(edge) }
            HStack(spacing: Self.panelGap) {
                if !model.isZen, edge == .leading { sideAppPanel(edge) }
                PageArea(model: model)
                    .overlay { if !model.isZen { AssistantOrbOverlay(model: model) } }
                    .overlay { if !model.isZen { DiscreetCardOverlay(model: model) } }
                if !model.isZen, let panel = model.dockedPanel {
                    SidePanelView(model: model, panel: panel)
                        .frame(width: 300)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
                if !model.isZen, edge == .trailing { sideAppPanel(edge) }
            }
            .padding(paddedInsets(showsBar: showsBar, edge: edge))
            if showsBar, edge == .trailing { bar(edge) }
        }
        .onChange(of: model.settings.settings.sideApps.apps) { model.sideApps?.appsDidChange() }
    }

    /// The bar takes the margin on its side: the page keeps its 8 pt gap to the bar's icons.
    private func paddedInsets(showsBar: Bool, edge: HorizontalEdge) -> EdgeInsets {
        guard showsBar else { return insets }
        var padded = insets
        if edge == .leading { padded.leading = 4 } else { padded.trailing = 4 }
        return padded
    }

    private func bar(_ edge: HorizontalEdge) -> some View {
        SideAppsBar(model: model)
            // On the left the window buttons need the top corner.
            .padding(.top, edge == .leading && !model.windowControlsHaveRoom ? insets.top + 28 : insets.top)
            .padding(.bottom, insets.bottom)
            .transition(.move(edge: edge == .leading ? .leading : .trailing).combined(with: .opacity))
    }

    @ViewBuilder
    private func sideAppPanel(_ edge: HorizontalEdge) -> some View {
        if let host = model.sideApps, let app = host.shownApp, model.canShowSideApp(app) {
            SideAppPanel(model: model, host: host, app: app, pageEdge: edge == .leading ? .trailing : .leading)
                .frame(width: host.panelWidth)
                .transition(.move(edge: edge == .leading ? .leading : .trailing).combined(with: .opacity))
        }
    }
}

/// The page card, or one of Wisp's own pages in its place (`AppPage`). Moving to another tab, Space or address
/// closes the app page, so it never hides where you went.
struct PageArea: View {
    let model: BrowserWindowModel

    var body: some View {
        ZStack {
            ContentCard(model: model)
                .modifier(TabArrival(model: model))
                .opacity(model.appPage == nil ? 1 : 0)
                .allowsHitTesting(model.appPage == nil)
            if let page = model.appPage {
                AppPageCard(model: model, page: page)
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }
        }
        .onChange(of: model.store.selectedID) {
            if model.livePickID != nil { model.stopWatchPick() }
            model.closeAppPage()
        }
        .onChange(of: model.canUseBoards) {
            if !model.canUseBoards, model.livePickID != nil { model.stopWatchPick() }
        }
        .onChange(of: model.spaceID) { model.closeAppPage() }
        .onChange(of: model.selectedTab?.url) { model.closeAppPage() }
    }
}

/// Rename Tab…: a name of your own for a tab. Leaving it empty goes back to the page's title.
private struct RenameTabAlert: ViewModifier {
    let model: BrowserWindowModel
    @State private var name = ""
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .wispSheet(isPresented: Binding(get: { model.renamingTabID != nil },
                                            set: { if !$0 { model.renamingTabID = nil } })) {
                WispDialog("Rename tab", message: "Leave it empty to use the page's title.") {
                    EmptyView()
                } content: {
                    TextField("Name", text: $name)
                        .focused($focused)
                        .wispField(isFocused: focused)
                        .onSubmit { model.finishRenaming(name) }
                        .onAppear { focused = true }
                } actions: {
                    Button("Cancel") { model.renamingTabID = nil }
                        .keyboardShortcut(.cancelAction)
                    Button("Rename") { model.finishRenaming(name) }
                        .buttonStyle(.wispPrimary)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onChange(of: model.renamingTabID) { _, id in
                guard let id, let tab = model.allTabs.first(where: { $0.id == id }) else { return }
                name = tab.customTitle ?? tab.title
            }
    }
}
