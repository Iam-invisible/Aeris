import AppKit
import SwiftUI

/// Wisp's signature colors: black and white, like the icon (a white breeze on black), with grays in between.
///
/// Why: the brand needs a small, fixed palette that every brand moment (icon, mark, welcome, new tab,
/// empty states) draws from, so Wisp looks like itself no matter which Space color is active. Black and white
/// keeps the page the most colorful thing on screen. Space colors (`WispTheme.space(_:)`) are separate: they're
/// the user's choice, these are Wisp's.
public enum WispPalette {
    /// Near-black, the icon's background and the badge's fill. #0B0B0C
    public static let night = Color(red: 0.043, green: 0.043, blue: 0.047)
    /// The badge's lifted top edge. #2C2C2F
    public static let dusk = Color(red: 0.173, green: 0.173, blue: 0.184)

    /// The badge behind the mark: night with a soft lift at the top, like the icon.
    public static let gradient = LinearGradient(colors: [dusk, night], startPoint: .top, endPoint: .bottom)

    /// The app's accent: near-black in light mode, graphite gray in dark mode. Not white in dark mode, because
    /// macOS draws white labels on accented buttons and a white knob on accented switches.
    public static let accent = adaptive("WispAccent", light: 0.08, dark: 0.56)

    /// Brand text and the brand's black-or-white fills: near-black in light mode, near-white in dark mode.
    public static let ink = adaptive("WispInk", light: 0.04, dark: 0.97)

    /// The opposite of `ink`, for text on an ink fill.
    public static let paper = adaptive("WispPaper", light: 1.0, dark: 0.04)

    /// Faint wind lines (backdrops, empty states): the text color, so they show in both modes.
    public static let line = adaptive("WispLine", light: 0.1, dark: 0.95)

    private static func adaptive(_ name: String, light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: name) { appearance in
            let white = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: white, green: white, blue: white, alpha: 1)
        })
    }
}

/// Wisp's main call to action on brand screens (the welcome screen): a solid black capsule with white text in
/// light mode, white with black text in dark mode.
///
/// Why: the accent can't be pure white in dark mode (see `WispPalette.accent`), but the first button people see
/// should be truly black and white.
public struct WispPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(WispPalette.paper)
            .padding(.horizontal, 22)
            .frame(height: 40)
            .background(Capsule().fill(WispPalette.ink))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .contentShape(Capsule())
    }
}
