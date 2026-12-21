import BrowserCore
import DesignSystem
import SwiftUI

/// Automatic, Light or Dark as three small swatches.
struct AppearancePicker: View {
    @Binding var selection: AppAppearance
    var accent: Color = WispPalette.accent

    var body: some View {
        HStack(spacing: 12) {
            ForEach(AppAppearance.allCases) { appearance in
                Button { selection = appearance } label: {
                    VStack(spacing: 6) {
                        swatch(appearance)
                            .frame(width: 74, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selection == appearance ? accent : Color.primary.opacity(0.12),
                                              lineWidth: selection == appearance ? 2.5 : 1))
                        Text(appearance.displayName)
                            .font(.system(size: 11, weight: selection == appearance ? .semibold : .regular))
                            .foregroundStyle(selection == appearance ? Color.primary : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(appearance.displayName)
                .accessibilityAddTraits(selection == appearance ? [.isSelected] : [])
            }
        }
    }

    @ViewBuilder
    private func swatch(_ appearance: AppAppearance) -> some View {
        switch appearance {
        case .light: Color(white: 0.95)
        case .dark: Color(white: 0.16)
        case .system:
            HStack(spacing: 0) {
                Color(white: 0.95)
                Color(white: 0.16)
            }
        }
    }
}

/// A card that springs across with the chosen animation preset, so "Calm" and "Snappy" can be felt.
/// It replays whenever the preset changes, and on click.
struct MotionPreview: View {
    let preset: MotionPreset
    var accent: Color = WispPalette.accent
    @State private var moved = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accent.gradient)
                    .frame(width: 54, height: 36)
                    .scaleEffect(moved ? 1 : 0.86)
                    .offset(x: moved ? geo.size.width - 54 - 14 : 14)
            }
        }
        .frame(height: 56)
        .contentShape(Rectangle())
        .onTapGesture(perform: replay)
        .onChange(of: preset) { _, _ in replay() }
        .onAppear(perform: replay)
        .accessibilityLabel("Animation preview")
        .accessibilityHint("Click to play it again")
    }

    private func replay() {
        moved = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withMotion(preset) { moved = true }
        }
    }
}

/// Applies the light/dark choice to the whole app (and, through it, to pages that support dark mode).
@MainActor
enum AppearanceApplier {
    static func apply(_ appearance: AppAppearance) {
        NSApp.appearance = switch appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
