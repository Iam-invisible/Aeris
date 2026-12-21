import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ Look: the first Space's color, light or dark, and Lightweight Mode.
struct LookStep: View {
    let settings: SettingsStore
    let theme: WispTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SetupGroup(title: "Color") {
                // Two rows: one row of every color was wider than the column and ran under the preview.
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 8), count: 6), alignment: .leading, spacing: 8) {
                    ForEach(SpaceColor.allCases) { color in
                        ColorSwatch(color: color, isSelected: settings.settings.spaces.first?.color == color) {
                            withMotion(settings.settings.motion) {
                                settings.update { $0.spaces[0].color = color }
                            }
                        }
                    }
                }
            }
            SetupGroup(title: "Light or dark") {
                AppearancePicker(selection: settings.binding(\.appearance), accent: theme.accent)
            }
            SetupGroup(title: "Glass",
                       footnote: "Lightweight Mode swaps glass, blur and shadows for plain colors. It saves a little memory and battery.") {
                Toggle("Lightweight Mode", isOn: settings.binding(\.lightweightMode))
                    .toggleStyle(.wisp)
            }
        }
    }
}

/// A round color chip; the chosen one has a ring.
private struct ColorSwatch: View {
    let color: SpaceColor
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let theme = WispTheme.space(color)
        Button(action: select) {
            Circle()
                .fill(theme.swatch)
                .frame(width: 28, height: 28)
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? Color.primary.opacity(0.6) : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .wispHelp(color.displayName)
        .accessibilityLabel(color.displayName)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// Setup ▸ Motion: Calm, Default, Snappy or Off, with a preview that replays when you pick one.
struct MotionStep: View {
    let settings: SettingsStore
    let theme: WispTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            WispSegmentedPicker(selection: settings.binding(\.motion), options: Array(MotionPreset.allCases)) { $0.displayName }
                .frame(maxWidth: 360)
                .accessibilityLabel("Animations")
            MotionPreview(preset: settings.settings.motion, accent: theme.accent)
            Text(description(settings.settings.motion))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func description(_ preset: MotionPreset) -> String {
        switch preset {
        case .calm: "Slower, softer springs."
        case .standard: "Springy, but never in the way."
        case .snappy: "Quick and crisp."
        case .off: "No animation. Things just change."
        }
    }
}
