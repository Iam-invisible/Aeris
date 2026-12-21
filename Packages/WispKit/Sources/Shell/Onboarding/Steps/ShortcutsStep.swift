import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ Keyboard shortcuts: Arc, Chrome or Safari keys, each card showing a few shortcuts that differ.
/// Choosing one also sets what Control-Tab does.
struct ShortcutsStep: View {
    let settings: SettingsStore
    let theme: WispTheme

    /// The commands whose keys differ most between the sets, so the cards show something useful.
    private let samples: [ShortcutAction] = [.toggleSidebar, .nextTab, .nextSpace, .downloads]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(ShortcutPreset.allCases) { preset in card(preset) }
            }
            Text("You can change any shortcut in Settings ▸ Shortcuts.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func card(_ preset: ShortcutPreset) -> some View {
        let selected = settings.settings.shortcutPreset == preset
        let map = ShortcutMap(preset: preset)
        return Button {
            withMotion(settings.settings.motion) {
                settings.update {
                    $0.shortcutPreset = preset
                    $0.ctrlTabBehavior = preset.ctrlTabBehavior
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(preset.displayName).font(.system(size: 14, weight: .semibold))
                ForEach(samples) { action in
                    HStack {
                        Text(action.title).lineLimit(1)
                        Spacer(minLength: 6)
                        Text(map.keys(for: action) ?? "–").monospacedDigit()
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Control-Tab")
                    Spacer(minLength: 6)
                    Text(preset.ctrlTabBehavior == .recentlyUsed ? "Last tab" : "Next tab")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? theme.accent : Color.primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.displayName) shortcuts")
        .accessibilityHint(preset.summary)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
