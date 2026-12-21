import BrowserCore
import DesignSystem
import SwiftUI

/// A feature's on/off switch with its icon and a one-line summary (behind an ⓘ in Settings). Used in setup and on the
/// Settings pages that have a feature to themselves (Passwords, Bangs, VPN); the Tools page has `SettingsToolRow`. The switch
/// sits at the trailing edge in both (outside a Form, a plain Toggle puts it right after the text).
struct FeatureToggle: View {
    let settings: SettingsStore
    let feature: BrowserFeature
    /// More to know, after the summary in Settings' ⓘ.
    var more: String?
    @Environment(\.wispFormFooters) private var footers

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Label {
                if footers == .info {
                    // Settings: the summary is behind an ⓘ, like the rest of Settings' explanations.
                    HStack(spacing: 4) {
                        Text(feature.displayName)
                        WispInfoButton([feature.summary, more].compactMap { $0 }.joined(separator: "\n\n"), label: "About \(feature.displayName)")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.displayName)
                        Text(feature.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } icon: {
                Image(systemName: feature.systemImage)
                    .foregroundStyle(.tint)
            }
            Spacer(minLength: 0)
            WispSwitch(feature.displayName, isOn: Binding(
                get: { settings.settings.isEnabled(feature) },
                set: { on in
                    settings.update {
                        $0.setEnabled(feature, on)
                        // Turning on a tool turns on what it needs (Ask in the bar needs the Assistant).
                        if on { for needed in feature.requirements { $0.setEnabled(needed, true) } }
                    }
                }))
        }
    }
}
