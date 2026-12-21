import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowModel {
    /// The sidebar is drawn as the slim icon strip (`CompactSidebarView`): Settings ▸ Appearance, sidebar layouts only.
    var isSidebarCompact: Bool {
        let settings = settings.settings
        return settings.compactSidebar && settings.layout.isSidebar
    }

    /// How wide the sidebar is on screen: the strip's fixed width, or the width dragged on the full sidebar.
    var shownSidebarWidth: Double {
        isSidebarCompact ? CompactSidebarView.width : sidebarWidth
    }
}

/// The sidebar as a slim strip of icons: navigation, one favicon per tab, and the sidebar's buttons at the
/// bottom. Hover a tab for its title.
///
/// Why: the full sidebar spends a quarter of a small screen on tab titles. The strip keeps tabs one click away
/// for people who know their tabs by their icons, and gives the rest of the width to the page. It's the same
/// tabs, Spaces and buttons as the full sidebar, only arranged in a column, with the window buttons stacked at
/// the top (`WindowButtonsColumn`) on either side of the window.
struct CompactSidebarView: View {
    let model: BrowserWindowModel

    static let width: Double = 48

    var body: some View {
        VStack(spacing: 6) {
            if model.stripDrawsWindowButtons {
                WindowButtonsColumn(model: model)
                    .padding(.top, 8)
                    .padding(.bottom, 2)
            }
            VStack(spacing: 2) {
                SidebarToggleButton(model: model)
                NavButtons(model: model)
                IconButton("magnifyingglass", help: model.settings.shortcuts.hint("Edit address", for: .openLocation)) {
                    model.presentCommandBar(.currentTab)
                }
            }
            .padding(.top, model.stripDrawsWindowButtons ? 0 : SidebarMetrics.navRowTop + 4)

            Divider().padding(.horizontal, 10)

            CompactTabList(model: model, store: model.store)
                .id(model.spaceID)
                .frame(maxHeight: .infinity, alignment: .top)

            VStack(spacing: 2) {
                if !model.isPrivate {
                    ScrollView(.vertical, showsIndicators: false) {
                        SpaceSwitcher(model: model, isVertical: true)
                    }
                    // Seven rows (six Spaces and "+") before it scrolls, so the tabs keep most of the height.
                    .frame(maxHeight: 7 * 26)
                    .fixedSize(horizontal: false, vertical: true)
                }
                SoundMixerButton(model: model)
                DownloadsButton(model: model)
                if !model.vpnButtonInSideAppsBar { VPNButton(model: model) }
                ToolsMenuButton(model: model)
            }
            .padding(.bottom, 10)
        }
        .frame(width: Self.width)
    }
}

/// The current Space's tabs as favicons: pinned ones, a hairline, then "+" and the rest. Folders and split
/// pairs show their tabs one after another (a collapsed folder only shows the tab you're on).
private struct CompactTabList: View {
    let model: BrowserWindowModel
    let store: TabStore
    @Namespace private var selectionNamespace

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                let pinned = tabIDs(store.listItems(pinned: true))
                if !pinned.isEmpty {
                    ForEach(pinned, id: \.self) { tab($0) }
                    Rectangle().fill(Color.primary.opacity(0.07)).frame(width: 20, height: 1)
                        .frame(height: 9)
                        .contentShape(Rectangle())
                        .tabSectionDropTarget(pinned: true, model: model)
                }
                IconButton(WispIcon.newTab, help: model.settings.shortcuts.hint("New tab", for: .newTab), size: 32) {
                    model.presentCommandBar(.newTab)
                }
                .tabSectionDropTarget(pinned: false, model: model)
                ForEach(tabIDs(store.listItems(pinned: false)), id: \.self) { tab($0) }
            }
            // Room for the close button that pokes past a tab's top corner.
            .padding(.top, 5)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
    }

    @ViewBuilder
    private func tab(_ id: UUID) -> some View {
        if let tab = store.tab(id) {
            CompactTabIcon(tab: tab, isSelected: tab.id == store.selectedID,
                           isMultiSelected: model.isMultiSelected(tab.id), namespace: selectionNamespace, model: model)
                .opacity(model.draggedTabIDs.contains(tab.id) ? 0.45 : 1)
                .tabDragSource(tab, model: model)
                .tabDropTarget(tab, model: model)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }

    private func tabIDs(_ items: [TabListItem]) -> [UUID] {
        items.flatMap { item -> [UUID] in
            switch item {
            case .entry(let entry):
                return entry.tabIDs
            case .folder(let folder, let children):
                let ids = children.flatMap(\.tabIDs)
                return folder.isCollapsed ? ids.filter { $0 == store.selectedID } : ids
            }
        }
    }
}

/// One tab in the strip: its favicon on the selection pill, a dot while it plays sound, its title on hover.
/// Pointing at it shows a close button on its corner; double-clicking it edits
/// its address in the command bar, in the same tab.
private struct CompactTabIcon: View {
    let tab: BrowserTab
    let isSelected: Bool
    let isMultiSelected: Bool
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            MarkedTabIcon(tab: tab, size: 16)
                .opacity(tab.isLoading && tab.favicon == nil && tab.mark == nil ? 0 : 1)
            if tab.isLoading && tab.favicon == nil && tab.mark == nil {
                ProgressView().controlSize(.mini)
            }
        }
        .frame(width: 16, height: 16)
        .opacity(tab.isSleeping && !isSelected ? 0.55 : 1)
        .frame(width: 34, height: 32)
        .background {
            if isSelected {
                WispSelectionPill(theme: model.theme, cornerRadius: 9)
                    .matchedGeometryEffect(id: "selection", in: namespace)
            } else if isMultiSelected {
                shape.fill(Color.primary.opacity(0.085))
            } else if hovering {
                shape.fill(Color.primary.opacity(0.045))
            }
            if isMultiSelected { MultiSelectRing(cornerRadius: 9) }
        }
        .overlay(alignment: .topTrailing) {
            if tab.isAudible, !tab.isMuted, !hovering {
                Circle().fill(WispPalette.accent).frame(width: 5, height: 5).padding(3)
            }
        }
        .contentShape(shape)
        .onTapGesture {
            // The second click of a double-click: the first already picked the tab, so edit its address.
            if NSApp.currentEvent?.clickCount == 2 {
                model.select(tab.id)
                model.presentCommandBar(.currentTab)
            } else {
                model.clickTab(tab.id)
            }
        }
        .overlay(alignment: .topLeading) {
            if hovering {
                CompactCloseButton { model.close(tab.id) }
                    .wispHelp(model.settings.shortcuts.hint("Close tab", for: .closeTab))
                    .offset(x: -4, y: -4)
                    .transition(.opacity.combined(with: .scale(scale: 0.6)))
            }
        }
        .onHover { inside in
            hovering = inside
            if inside, !isSelected { model.warmUpTab(tab.id) }
        }
        .wispHelp(tab.displayTitle)
        .wispContextMenu { TabContextMenu(tab: tab, model: model) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.displayTitle)
        .accessibilityAddTraits(isSelected || isMultiSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { model.select(tab.id) }
    }
}

/// The small round close button on a tab's corner in the strip: big enough to hit, over the tile's edge so it
/// never covers the favicon's middle, where a click picks the tab.
private struct CompactCloseButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 7.5, weight: .bold))
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(width: 15, height: 15)
                .background(Circle().fill(.background))
                .overlay(Circle().strokeBorder(Color.primary.opacity(hovering ? 0.25 : 0.14), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                // A little more than the circle, so a quick move onto it doesn't miss.
                .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("Close tab")
    }
}
