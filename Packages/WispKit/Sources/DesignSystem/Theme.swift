import BrowserCore
import SwiftUI

/// Window colors: each Space has its own (`space(_:)`), and private windows get a dark one.
public struct WispTheme: Equatable, Sendable {
    public var top: Color
    public var bottom: Color
    /// Selected-tab highlight and focus accents.
    public var accent: Color
    /// Colors for dark mode. Nil uses `top`/`bottom`, more faintly.
    public var darkTop: Color?
    public var darkBottom: Color?
    /// How much the gradient covers the window's blur, in light and dark mode. Nil uses the usual strength.
    public var strength: (light: Double, dark: Double)?
    /// The swatch's colors when they aren't `top`/`bottom` (Sage's window is nearly white, its swatch is sage).
    public var swatchColors: [Color]?

    public init(top: Color, bottom: Color, accent: Color, darkTop: Color? = nil, darkBottom: Color? = nil,
                strength: (light: Double, dark: Double)? = nil, swatchColors: [Color]? = nil) {
        self.top = top
        self.bottom = bottom
        self.accent = accent
        self.darkTop = darkTop
        self.darkBottom = darkBottom
        self.strength = strength
        self.swatchColors = swatchColors
    }

    public static func == (lhs: WispTheme, rhs: WispTheme) -> Bool {
        lhs.top == rhs.top && lhs.bottom == rhs.bottom && lhs.accent == rhs.accent && lhs.darkTop == rhs.darkTop
            && lhs.darkBottom == rhs.darkBottom && lhs.strength?.light == rhs.strength?.light
            && lhs.strength?.dark == rhs.strength?.dark && lhs.swatchColors == rhs.swatchColors
    }

    /// True for themes that are mostly white (Breeze), where white highlights need an edge to show.
    public var isAiry: Bool { strength != nil }

    /// The gradient for color pickers and Space dots. The airy (black and white) theme shows as white into black.
    public var swatch: LinearGradient {
        let colors = swatchColors ?? (isAiry ? [Color.white, Color(white: 0.12)] : [top, bottom])
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The color of an icon drawn on `swatch`: white on every swatch, with a shadow-free mid-gray on the black and
    /// white one so it shows on both halves.
    public var swatchForeground: Color { isAiry && swatchColors == nil ? Color(white: 0.5) : .white }

    /// Breeze, Wisp's own colors: black and white like the icon. Airy white into soft gray in light mode, near-black
    /// in dark mode, and a black (light) or graphite (dark) accent (`WispPalette`).
    public static let standard = WispTheme(
        top: Color(white: 1.0),
        bottom: Color(white: 0.94),
        accent: WispPalette.accent,
        darkTop: Color(white: 0.11),
        darkBottom: Color(white: 0.06),
        strength: (light: 0.92, dark: 0.86)
    )

    /// Dark slate for private windows, so they're unmistakable.
    public static let privateBrowsing = WispTheme(
        top: Color(red: 0.16, green: 0.17, blue: 0.24),
        bottom: Color(red: 0.29, green: 0.20, blue: 0.38),
        accent: Color(red: 0.64, green: 0.52, blue: 1.0)
    )

    /// The window colors for a Space color. Breeze is the standard theme.
    public static func space(_ color: SpaceColor) -> WispTheme {
        func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        return switch color {
        case .breeze: .standard
        case .sage: WispSage.theme
        // Polished silver: pale cool metal into a deeper steel (gunmetal in dark mode), with a silver accent.
        case .silver: WispTheme(top: rgb(0.91, 0.92, 0.94), bottom: rgb(0.72, 0.74, 0.78), accent: WispPalette.silver,
                                darkTop: rgb(0.24, 0.25, 0.27), darkBottom: rgb(0.13, 0.13, 0.15))
        case .lavender: WispTheme(top: rgb(0.56, 0.53, 0.98), bottom: rgb(0.93, 0.60, 0.80), accent: rgb(0.42, 0.36, 0.95))
        case .rose: WispTheme(top: rgb(0.96, 0.56, 0.66), bottom: rgb(0.99, 0.74, 0.62), accent: rgb(0.88, 0.32, 0.48))
        case .ocean: WispTheme(top: rgb(0.36, 0.62, 0.98), bottom: rgb(0.45, 0.85, 0.93), accent: rgb(0.16, 0.46, 0.92))
        case .mint: WispTheme(top: rgb(0.44, 0.86, 0.72), bottom: rgb(0.70, 0.92, 0.62), accent: rgb(0.10, 0.62, 0.48))
        case .sunset: WispTheme(top: rgb(0.99, 0.62, 0.38), bottom: rgb(0.95, 0.46, 0.62), accent: rgb(0.90, 0.40, 0.16))
        case .sand: WispTheme(top: rgb(0.93, 0.82, 0.62), bottom: rgb(0.86, 0.72, 0.58), accent: rgb(0.68, 0.50, 0.26))
        case .forest: WispTheme(top: rgb(0.30, 0.62, 0.46), bottom: rgb(0.52, 0.72, 0.40), accent: rgb(0.16, 0.50, 0.32))
        case .graphite: WispTheme(top: rgb(0.52, 0.55, 0.62), bottom: rgb(0.70, 0.70, 0.76), accent: rgb(0.34, 0.37, 0.46))
        }
    }
}
