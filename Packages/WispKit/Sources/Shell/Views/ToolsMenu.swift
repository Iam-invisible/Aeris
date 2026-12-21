import BrowserCore
import DesignSystem
import SwiftUI

/// Where the Tools menu is drawn from: its button in the sidebar or tab bar, or the window's top-left corner when
/// neither is showing (the sidebar hidden, or Focus) and it was opened with its shortcut.
enum ToolsMenuAnchor: Equatable {
    case button, corner
}

extension BrowserWindowModel {
    /// Opens or closes the Tools menu from wherever it can be seen: its button when the sidebar or tab bar is up,
    /// else the top-left corner.
    func toggleToolsMenu() {
        if toolsMenu != nil {
            toolsMenu = nil
        } else {
            toolsMenu = isSidebarVisible && !isFocusing ? .button : .corner
        }
    }

    /// The Tools menu's binding for one anchor, so only one of them ever draws the card.
    func toolsMenuBinding(_ anchor: ToolsMenuAnchor) -> Binding<Bool> {
        Binding(get: { self.toolsMenu == anchor },
                set: { self.toolsMenu = $0 ? anchor : nil })
    }
}

/// The Tools menu's button, the same one in the sidebar's bottom row, the slim sidebar and the tab bar: tools to run,
/// switches to flip, and the way to Settings.
struct ToolsMenuButton: View {
    let model: BrowserWindowModel
    /// The sidebars have it at the bottom, so the card opens upward there.
    var placement: WispPopoverPlacement = .above

    var body: some View {
        IconButton("bolt", help: model.settings.shortcuts.hint("Tools and settings", for: .quickMenu)) {
            model.toolsMenu = model.toolsMenu == nil ? .button : nil
        }
        .wispPopover(isPresented: model.toolsMenuBinding(.button), placement: placement) {
            ToolsMenuCard(model: model)
        }
    }
}

/// An empty spot under the window's top-left corner that the Tools menu opens from when its button is hidden.
/// Draws nothing and takes no clicks.
struct ToolsMenuCornerAnchor: View {
    let model: BrowserWindowModel

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .padding(.leading, SidebarMetrics.toggleLeading)
            .padding(.top, SidebarMetrics.navRowTop + SidebarMetrics.navRowHeight)
            .allowsHitTesting(false)
            .wispPopover(isPresented: model.toolsMenuBinding(.corner)) {
                ToolsMenuCard(model: model)
            }
    }
}

/// The Tools menu: tools for this page and for any time side by side, the switches people flip during the day and how
/// Wisp looks under them, and All tools, All tabs and Settings along the bottom. Made only while open
/// (the pop-up host builds it on demand), so it costs nothing until used.
///
/// Why one menu: there used to be two small ones, ⚡ to run tools and "…" to flip switches, and nothing said which was
/// which. Every tool runs the same action as its menu item or "/" command. Tools that are off aren't listed
/// (search offers to turn them on); with no page open, the page tools are dimmed under "Open a page first", so the
/// menu doesn't change shape as you move between pages.
struct ToolsMenuCard: View {
    let model: BrowserWindowModel

    var body: some View {
        // A short window scrolls the card instead of cutting it off.
        ViewThatFits(in: .vertical) {
            card
            ScrollView(.vertical) { card }
                .frame(height: max(200, (model.hostWindow?.contentView?.bounds.height ?? 420) - 16))
        }
        .environment(\.wispMenuDismiss, WispMenuDismissAction { [model] in model.toolsMenu = nil })
    }

    /// Both columns in both rows, so the four groups line up.
    static let columnWidth: CGFloat = 250

    private var card: some View {
        let list = ToolsMenuList(place: model.place, pinned: model.settings.settings.pinnedTools, status: model.status(of:))
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 10) {
                pageTools(list.page).frame(width: Self.columnWidth)
                anytimeTools(list.anytime).frame(width: Self.columnWidth)
            }
            .buttonStyle(ToolsMenuRowStyle())
            WispDivider().padding(.horizontal, 6)
            HStack(alignment: .top, spacing: 10) {
                ToolsMenuSwitches(model: model).frame(width: Self.columnWidth)
                ToolsMenuLook(settings: model.settings).frame(width: Self.columnWidth)
            }
            WispDivider().padding(.horizontal, 6)
            footer
        }
        .padding(6)
        .fixedSize()
    }

    private func pageTools(_ tools: [WispTool]) -> some View {
        let hasPage = model.hasPageInFront
        return VStack(alignment: .leading, spacing: 1) {
            ToolsMenuHeader("This page", note: hasPage ? nil : "Open a page first")
            // Each row is dimmed on its own, so its pin still works with no page open.
            ForEach(tools) { row($0, isEnabled: hasPage) }
            Group {
                if model.canExplain, model.place != .dev {
                    ToolsMenuRow(title: "Explain selection simply", symbol: "text.bubble", keys: nil) {
                        model.explainSelection()
                    }
                }
                if model.place == .dev {
                    ToolsMenuRow(title: "Copy link", symbol: "doc.on.doc",
                                 keys: model.settings.shortcuts.keys(for: .copyLink)) {
                        model.copyLink()
                        model.showPageToolNote("Copied the link")
                    }
                }
            }
            .disabled(!hasPage)
            .accessibilityHint(hasPage ? "" : "Open a page first")
        }
    }

    private func anytimeTools(_ tools: [WispTool]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ToolsMenuHeader("Any time")
            ForEach(tools) { row($0) }
            row(.panic)
        }
    }

    private var footer: some View {
        HStack(spacing: 2) {
            ToolsMenuRow(title: "All tools", symbol: "magnifyingglass", keys: "/", leavesRoomForPin: false) {
                model.presentCommandBar(.newTab)
                model.setCommandText("/", isDeletion: false)
            }
            if !model.store.tabs.isEmpty {
                ToolsMenuRow(title: "All tabs", symbol: "square.grid.2x2",
                             keys: model.settings.shortcuts.keys(for: .showAllTabs), leavesRoomForPin: false) { model.toggleOverview() }
            }
            ToolsMenuRow(title: "Settings…", symbol: "gearshape", keys: "⌘,", leavesRoomForPin: false) { model.showAppPage(.settings) }
        }
        .buttonStyle(ToolsMenuRowStyle())
    }

    private func row(_ tool: WispTool, isEnabled: Bool = true) -> some View {
        PinnableToolRow(model: model, tool: tool) {
            ToolsMenuRow(title: title(tool), symbol: tool.symbol, keys: keys(tool)) {
                if tool == .studySession, let study = model.studyTools, study.isStudying {
                    study.end()
                } else {
                    model.perform(tool)
                }
            }
            .disabled(!isEnabled)
            .accessibilityHint(isEnabled ? "" : "Open a page first")
        }
    }

    private func title(_ tool: WispTool) -> String {
        switch tool {
        case .studySession: model.studyTools?.isStudying == true ? "End study session" : "Start a study session"
        case .focus: model.isFocusing ? "End focus" : tool.title
        default: tool.title
        }
    }

    private func keys(_ tool: WispTool) -> String? {
        let action: ShortcutAction? = switch tool {
        case .reader: .reader
        case .translate: .translate
        case .screenshot: .screenshotArea
        case .boosts: .boost
        case .notes: .notes
        case .summarize: .summarizePage
        case .askAssistant: .assistant
        case .focus: .focus
        case .hardReload: .reloadIgnoringCache
        case .activityMonitor: .activityMonitor
        case .panic: .panic
        default: nil
        }
        return action.flatMap(model.settings.shortcuts.keys(for:))
    }
}

/// A tool's row with its pin over the trailing end (`ToolsMenuRow` leaves the room). The pin sits on top of the row's
/// button, not inside it, so pinning neither runs the tool nor closes the menu.
private struct PinnableToolRow<Row: View>: View {
    let model: BrowserWindowModel
    let tool: WispTool
    @ViewBuilder let row: Row
    @State private var hovering = false

    var body: some View {
        row
            .overlay(alignment: .trailing) {
                PinToolButton(model: model, tool: tool, isRevealed: hovering).padding(.trailing, 4)
            }
            .onHover { hovering = $0 }
    }
}

/// One Tools menu row: icon and title, with its keys on the right.
private struct ToolsMenuRow: View {
    let title: String
    let symbol: String
    let keys: String?
    /// Room at the end for the pin, the same on every row of the two tool columns so the keys line up.
    var leavesRoomForPin = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 22, height: 22)
                    .background(ToolsMenuChip())
                Text(title)
                Spacer(minLength: 14)
                if let keys {
                    ToolsMenuKeys(keys)
                }
            }
            .padding(.trailing, leavesRoomForPin ? PinToolButton.width - 2 : 0)
        }
    }
}

/// A group heading ("THIS PAGE") in the brand's wide type, in silver.
struct ToolsMenuHeader: View {
    let title: String
    /// Why the rows under it can't run right now.
    let note: String?
    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String, note: String? = nil) {
        self.title = title
        self.note = note
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title.uppercased())
                .wispTitleFont(9.5)
                .tracking(0.8)
                .foregroundStyle(WispPalette.silverInk(dark: colorScheme == .dark))
            // Always there, so the title sits at the same height beside a heading without a note.
            Text(note ?? " ").font(.system(size: 11)).foregroundStyle(.secondary)
                .accessibilityHidden(note == nil)
        }
        .frame(height: 14) // The same with or without a note, so headings side by side line up.
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 3)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The small rounded square behind a row's icon: a faint silver tile.
private struct ToolsMenuChip: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(WispPalette.silverSheen(dark: colorScheme == .dark).opacity(colorScheme == .dark ? 0.55 : 0.7))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}

/// A shortcut as little keycaps ("⇧⌘R"), in the rounded type.
private struct ToolsMenuKeys: View {
    let keys: String

    init(_ keys: String) {
        self.keys = keys
    }

    var body: some View {
        Text(keys)
            .font(.system(size: 10.5, weight: .medium))
            .monospacedDigit()
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 17)
            .background(RoundedRectangle(cornerRadius: 4.5, style: .continuous).fill(Color.primary.opacity(0.07)))
            .opacity(0.75)
    }
}

/// Tools menu rows: Wisp's rounded type, and a shining silver fill under the pointer (instead of the Space color).
/// Closes the card, then runs the action, like every Wisp menu row.
private struct ToolsMenuRowStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ToolsMenuRowButton(configuration: configuration)
    }
}

private struct ToolsMenuRowButton: View {
    let configuration: PrimitiveButtonStyleConfiguration
    @Environment(\.wispMenuDismiss) private var dismiss

    var body: some View {
        Button {
            dismiss()
            configuration.trigger()
        } label: {
            configuration.label
        }
        .buttonStyle(ToolsMenuRowLook())
    }
}

private struct ToolsMenuRowLook: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ToolsMenuRowBody(label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct ToolsMenuRowBody<Label: View>: View {
    let label: Label
    let isPressed: Bool
    @State private var hovering = false
    @State private var pointer: CGPoint?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let lit = hovering && isEnabled
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.trailing, 8)
            .frame(minHeight: 30)
            .foregroundStyle(Color.primary)
            .background {
                if lit { WispLiquidSilver(shape, pointer: pointer).opacity(isPressed ? 0.75 : 1) }
            }
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    hovering = true
                    pointer = point
                case .ended:
                    hovering = false
                    pointer = nil
                }
            }
            .overlay(WispFocusRing(shape))
    }
}
