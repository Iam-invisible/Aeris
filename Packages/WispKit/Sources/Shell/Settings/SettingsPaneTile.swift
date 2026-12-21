import BrowserCore
import DesignSystem
import SwiftUI

/// Each Settings section's icon: a plain glyph in the current foreground style (Wisp's own where it has one).
///
/// Why plain: Settings lives in the browser window now, and colored tiles made it look like a different app.
struct SettingsPaneTile: View {
    let pane: SettingsPane
    var size: CGFloat = 16

    var body: some View {
        glyph
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var glyph: some View {
        if let icon = pane.wispIcon {
            WispIconView(icon, size: size * 0.95, weight: 1.1)
        } else {
            Image(systemName: pane.tileSymbol)
                .font(.system(size: size * 0.8, weight: .medium))
        }
    }
}

extension SettingsPane {
    /// Wisp's own icon for the section, when it has one.
    var wispIcon: WispIcon? {
        switch self {
        case .general: .settings
        case .privacy: .shields
        case .spaces: .spark
        default: nil
        }
    }

    /// The section's SF Symbol (outline, to match Wisp's line icons).
    var tileSymbol: String {
        switch self {
        case .appearance: "paintbrush"
        case .tabs: "square.on.square"
        case .passwords: "key"
        case .extensions: "puzzlepiece.extension"
        case .importing: "square.and.arrow.down"
        default: systemImage
        }
    }
}
