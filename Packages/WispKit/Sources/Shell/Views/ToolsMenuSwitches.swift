import BrowserCore
import DesignSystem
import SwiftUI

/// The Tools menu's switches: dark pages, ad blocking, Lightweight Mode, battery saver and Proton VPN.
///
/// Why these: they're the ones that change with the moment (a dark room, a site that breaks with blocking, a
/// small screen, running on battery). Everything else is set once, so it stays in Settings.
struct ToolsMenuSwitches: View {
    let model: BrowserWindowModel

    private var store: SettingsStore { model.settings }

    var body: some View {
        let settings = store.settings
        VStack(alignment: .leading, spacing: 0) {
            ToolsMenuHeader("Switches")
            Group {
                row("Dark pages", icon: "moon", isOn: store.binding(\.darkPagesOn))
                row("Block ads and trackers", icon: "shield", isOn: Binding(
                    get: { settings.shieldsLevel != .off },
                    set: { on in store.update { $0.shieldsLevel = on ? .standard : .off } }))
                row("Lightweight Mode", icon: "leaf", isOn: store.binding(\.lightweightMode))
                row("Battery saver", icon: "battery.75percent", isOn: store.binding(\.batterySaver))
                if model.isEnabled(.vpn), let vpn = model.vpn { VPNQuickRow(vpn: vpn) }
            }
            .padding(.horizontal, 8)
        }
    }

    /// A label on the left and its switch lined up on the right, like Settings' rows.
    private func row(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(title).font(.system(size: 12.5)).lineLimit(1)
            Spacer(minLength: 8)
            WispSwitch(title, isOn: isOn)
        }
        .padding(.vertical, 5)
    }
}

/// How Wisp looks, in the Tools menu: light or dark, and where the tabs sit.
struct ToolsMenuLook: View {
    let settings: SettingsStore
    @Environment(\.wispMotion) private var motion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ToolsMenuHeader("Look")
            Group {
                WispSegmentedPicker(selection: settings.binding(\.appearance), options: AppAppearance.allCases) {
                    $0.displayName
                }
                HStack(spacing: 6) {
                    ForEach(TabLayout.allCases) { layout in
                        LayoutChip(layout: layout, isSelected: settings.settings.layout == layout) {
                            withMotion(motion) { settings.update { $0.layout = layout } }
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
        }
    }
}

/// One tab layout as a small picture: where the tabs sit in the window.
private struct LayoutChip: View {
    let layout: TabLayout
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(isSelected ? 0.12 : hovering ? 0.06 : 0.03)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isSelected ? 0.25 : 0), lineWidth: 1))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(layout.displayName)
        .accessibilityLabel(layout.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var symbol: String {
        switch layout {
        case .sidebarLeft: "sidebar.left"
        case .sidebarRight: "sidebar.right"
        case .compactTop: "rectangle.topthird.inset.filled"
        case .compactBottom: "rectangle.bottomthird.inset.filled"
        }
    }
}
