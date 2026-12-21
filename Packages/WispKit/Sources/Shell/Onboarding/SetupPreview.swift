import BrowserCore
import DesignSystem
import SwiftUI

/// A live picture of the browser as setup changes it: tab layout, first Space's color, light or dark,
/// Lightweight Mode and every Space's icon. Shown beside the Layout, Look, Motion and Spaces steps.
struct SetupPreview: View {
    let settings: BrowserSettings

    var body: some View {
        let theme = WispTheme.space(settings.spaces.first?.color ?? .breeze)
        VStack(spacing: 12) {
            LayoutPreview(layout: settings.layout, theme: theme)
                .id(settings.layout)
                .transition(.opacity)
                .shadow(color: .black.opacity(settings.lightweightMode ? 0 : 0.22), radius: 18, y: 8)
                .environment(\.colorScheme, colorScheme)
            HStack(spacing: 8) {
                ForEach(settings.spaces) { space in
                    SpaceBadge(space: space, size: 24, shape: .circle)
                        .wispHelp(space.name)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Spaces: " + settings.spaces.map(\.name).joined(separator: ", "))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Preview")
    }

    private var colorScheme: ColorScheme {
        switch settings.appearance {
        case .light: .light
        case .dark: .dark
        case .system: NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
        }
    }
}
