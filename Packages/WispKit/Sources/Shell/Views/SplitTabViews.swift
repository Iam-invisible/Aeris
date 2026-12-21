import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// A split view pair in the sidebar: one row with both tabs side by side, left pane first, so the tab list
/// matches what's on screen. The row gets the selection highlight while the pair is shown, and the focused
/// half is marked inside it.
struct SplitTabRow: View {
    let split: TabSplit
    let left: BrowserTab
    let right: BrowserTab
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shown = model.isVisible(left.id)
        HStack(spacing: 0) {
            SplitHalf(tab: left, isShown: shown, model: model, style: .sidebar)
            SplitSeam()
            SplitHalf(tab: right, isShown: shown, model: model, style: .sidebar)
        }
        .frame(height: 34)
        .background {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            if shown {
                WispSelectionPill(theme: model.theme)
                    .matchedGeometryEffect(id: "selection", in: namespace)
            } else {
                // A faint fill keeps the two halves reading as one unit.
                shape.fill(Color.primary.opacity(0.04))
            }
        }
        .wispHelp("Split view: \(left.displayTitle) and \(right.displayTitle)")
    }
}

/// A split view pair in the compact tab bar: one chip with both tabs.
struct CompactSplitChip: View {
    let split: TabSplit
    let left: BrowserTab
    let right: BrowserTab
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shown = model.isVisible(left.id)
        let pinned = left.isPinned && right.isPinned
        HStack(spacing: 0) {
            SplitHalf(tab: left, isShown: shown, model: model, style: pinned ? .icon : .chip)
            SplitSeam()
            SplitHalf(tab: right, isShown: shown, model: model, style: pinned ? .icon : .chip)
        }
        .frame(width: pinned ? 70 : 280, height: 32)
        .background {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            if shown {
                WispSelectionPill(theme: model.theme)
                    .matchedGeometryEffect(id: "selection", in: namespace)
            } else {
                shape.fill(Color.primary.opacity(0.05))
            }
        }
    }
}

/// The thin line between the two halves.
private struct SplitSeam: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.18))
            .frame(width: 1, height: 16)
    }
}

/// One tab inside a split row or chip. Click selects it (focuses that pane); it can be dragged, closed and
/// right-clicked like any tab.
private struct SplitHalf: View {
    enum Style { case sidebar, chip, icon }

    let tab: BrowserTab
    let isShown: Bool
    let model: BrowserWindowModel
    let style: Style
    @State private var hovering = false

    var body: some View {
        let isFocused = isShown && model.store.selectedID == tab.id
        let dimmed = tab.isSleeping && !isShown
        HStack(spacing: 6) {
            MarkedTabIcon(tab: tab, size: style == .sidebar ? 16 : 14)
                .opacity(dimmed ? 0.55 : 1)
            if style != .icon {
                Text(tab.displayTitle)
                    .font(.system(size: style == .sidebar ? 12.5 : 12, weight: isFocused ? .medium : .regular))
                    .foregroundStyle(dimmed ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                if hovering {
                    Button { model.close(tab.id) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .wispHelp("Close tab")
                }
            }
        }
        .padding(.horizontal, style == .icon ? 0 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // The focused pane's half gets its own soft fill inside the shared highlight.
            if isFocused || hovering {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(isFocused ? 0.08 : 0.05))
                    .padding(3)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let picking = !NSEvent.modifierFlags.isDisjoint(with: [.command, .shift])
            if isFocused, style == .chip, !picking { model.presentCommandBar(.currentTab) } else { model.clickTab(tab.id) }
        }
        .onHover { hovering = $0 }
        .overlay { if model.isMultiSelected(tab.id) { MultiSelectRing(cornerRadius: 7).padding(3) } }
        .opacity(model.draggedTabIDs.contains(tab.id) ? 0.45 : 1)
        .tabDragSource(tab, model: model)
        .tabDropTarget(tab, model: model)
        .wispContextMenu { TabContextMenu(tab: tab, model: model) }
        .wispHelp(tab.displayTitle)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(tab.displayTitle), split view")
        .accessibilityAddTraits(isFocused ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { model.select(tab.id) }
    }
}
