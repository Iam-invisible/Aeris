import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Horizontal tabs for the compact layouts (top or bottom of the window).
struct CompactTabBar: View {
    /// The bar's height, pinned or peeking in over the page (`CompactBarPeek`).
    static let height: CGFloat = 44
    let model: BrowserWindowModel
    let reservesTrafficLights: Bool
    @Namespace private var selectionNamespace

    var body: some View {
        HStack(spacing: 4) {
            if reservesTrafficLights { Spacer().frame(width: 72) }
            if !model.isPrivate { SpaceMenuButton(model: model) }
            NavButtons(model: model)
            let favorites = model.library.favorites
            if !favorites.isEmpty {
                HStack(spacing: 2) {
                    ForEach(favorites.prefix(8)) { FavoriteTile(favorite: $0, model: model, size: .compact) }
                }
                WispDivider(.vertical).frame(height: 20).padding(.horizontal, 2)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 4) {
                    let dragged = model.draggedTabIDs
                    ForEach([true, false], id: \.self) { pinned in
                        TabIslands(store: model.store, pinned: pinned, enabled: model.settings.settings.polish.islands, horizontal: true) {
                            item($0, dragged: dragged)
                                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                        removal: .opacity.combined(with: .scale(scale: 0.9))))
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.never)
            IconButton(WispIcon.overview, help: model.settings.shortcuts.hint("Show all tabs", for: .showAllTabs), isEnabled: !model.store.tabs.isEmpty) {
                model.toggleOverview()
            }
            PageToolButtons(model: model)
            ExtensionsToolbar(model: model)
            ShieldsButton(model: model)
            if !model.vpnButtonInSideAppsBar { VPNButton(model: model, placement: .below) }
            SoundMixerButton(model: model)
            MiniPlayerButton(model: model)
            StudySessionButton(model: model)
            DownloadsButton(model: model)
            ToolsMenuButton(model: model, placement: .below)
            IconButton(WispIcon.newTab, help: model.settings.shortcuts.hint("New tab", for: .newTab)) { model.presentCommandBar(.newTab) }
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
    }

    /// A tab or split pair, or a folder chip followed by its tabs while it's open (only the tab in front while
    /// it's closed), on one faint shared background.
    @ViewBuilder
    private func item(_ item: TabListItem, dragged: Set<UUID>) -> some View {
        switch item {
        case .entry(let entry):
            chip(entry, dragged: dragged)
        case .folder(let folder, let children):
            let selected = model.store.selectedID
            let shown = folder.isCollapsed ? children.filter { $0.tabIDs.contains { $0 == selected } } : children
            HStack(spacing: 4) {
                CompactFolderChip(folder: folder, count: children.reduce(0) { $0 + $1.tabIDs.count },
                                  isDropTarget: model.folderDropTargetID == folder.id,
                                  isRenaming: model.renamingFolderID == folder.id, model: model)
                    .opacity(model.draggingFolderID == folder.id ? 0.45 : 1)
                    .folderDragSource(folder, model: model)
                    .folderDropTarget(folder, model: model)
                ForEach(shown) {
                    chip($0, dragged: dragged)
                        .transition(.opacity.combined(with: .offset(x: -8)))
                }
            }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.03)))
        }
    }

    /// A tab chip, or one joined chip for a split view pair.
    @ViewBuilder
    private func chip(_ entry: TabListEntry, dragged: Set<UUID>) -> some View {
        switch entry {
        case .single(let id):
            if let item = model.store.tab(id) {
                CompactChipItem(tab: item, isSelected: item.id == model.store.selectedID,
                                isMultiSelected: model.isMultiSelected(item.id),
                                isDragged: dragged.contains(item.id), namespace: selectionNamespace, model: model)
            }
        case .pair(let split):
            if let left = model.store.tab(split.left), let right = model.store.tab(split.right) {
                CompactSplitChip(split: split, left: left, right: right, namespace: selectionNamespace, model: model)
            }
        }
    }
}

/// A chip with its drag and drop handlers, as its own view so unchanged chips are skipped on a tab switch.
private struct CompactChipItem: View {
    let tab: BrowserTab
    let isSelected: Bool
    let isMultiSelected: Bool
    let isDragged: Bool
    let namespace: Namespace.ID
    let model: BrowserWindowModel

    var body: some View {
        CompactTabChip(tab: tab, isSelected: isSelected, isMultiSelected: isMultiSelected, namespace: namespace,
                       model: model)
            .opacity(isDragged ? 0.45 : 1)
            .tabDragSource(tab, model: model)
            .tabDropTarget(tab, model: model)
    }
}

struct CompactTabChip: View {
    let tab: BrowserTab
    let isSelected: Bool
    /// One of several tabs picked with ⌘-click or ⇧-click.
    var isMultiSelected = false
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 7) {
            MarkedTabIcon(tab: tab, size: 14)
                .opacity(tab.isSleeping && !isSelected ? 0.55 : 1)
            if !tab.isPinned {
                BreezeText(tab.displayTitle, animatesChanges: tab.customTitle != nil)
                    .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(tab.isSleeping && !isSelected ? .secondary : .primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                ReadingEstimate(tab: tab)
                TabAudioButton(model: model, tab: tab, size: 10)
                Button { model.close(tab.id) } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .opacity(hovering || isSelected ? 1 : 0)
            }
        }
        .padding(.horizontal, 10)
        .frame(width: tab.isPinned ? 38 : 190, height: 32)
        .background {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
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
        .contentShape(Rectangle())
        .onTapGesture {
            let picking = !NSEvent.modifierFlags.isDisjoint(with: [.command, .shift])
            if isSelected, !picking { model.presentCommandBar(.currentTab) } else { model.clickTab(tab.id) }
        }
        .onHover { inside in
            hovering = inside
            // As in the sidebar: pointing at a tab starts getting it ready (wakes a sleeping one, connects early).
            if inside, !isSelected { model.warmUpTab(tab.id) }
        }
        .wispContextMenu { TabContextMenu(tab: tab, model: model) }
        .wispHelp(tab.originalTitleIfRenamed.map { "\(tab.displayTitle) — \($0)" } ?? tab.displayTitle)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { model.select(tab.id) }
    }
}
