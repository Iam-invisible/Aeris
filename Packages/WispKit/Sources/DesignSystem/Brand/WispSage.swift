import AppKit
import SwiftUI

/// Sage: Wisp's look, a muted grey-green with black and white (DECISIONS.md "Sage", boards in docs/design).
///
/// Why: the look is more than a window tint. Its panels (a vertical gradient, pale into sage in light mode and
/// near-black into deep sage in dark mode), its big figures with accent-colored decimals and its black or pale-sage
/// pills all need to come from one place, so every screen that wears Sage matches the design. Plain colors and
/// gradients, nothing loaded: it costs nothing when a Space uses another color.
public enum WispSage {
    /// Top of light panels and the window. #F4F6EF
    public static let pale = hex(0xF4F6EF)
    /// Bottom of light panels. #B9C6A8
    public static let mid = hex(0xB9C6A8)
    /// The light-mode accent and figure decimals. #556348
    public static let deep = hex(0x556348)
    /// Top of dark panels. #0A0D09
    public static let darkest = hex(0x0A0D09)
    /// Bottom of dark panels. #5A6B4E
    public static let darkMid = hex(0x5A6B4E)
    /// Dark-mode pills and figure decimals. #CFDBBF
    public static let glow = hex(0xCFDBBF)
    /// Text on light panels: a near-black with a hint of green. #14160F
    public static let ink = hex(0x14160F)

    /// The app accent (selected tab, switches, focus): deep sage in light mode, a lighter sage in dark mode. Not
    /// `glow`, because macOS draws white labels on accented buttons and a white knob on accented switches.
    public static let accent = adaptive("WispSageAccent", light: 0x556348, dark: 0x7D9270)

    /// Decimals and units in figures, and small accent text: deep sage in light mode, glow in dark mode.
    public static let figureAccent = adaptive("WispSageFigure", light: 0x556348, dark: 0xCFDBBF)

    /// The window: almost white with a breath of sage in light mode, near-black with a green tint in dark mode.
    /// Strong like Breeze, so the color reads the same over any desktop.
    public static let theme = WispTheme(
        top: hex(0xF6F8F2), bottom: hex(0xDCE4D2), accent: accent,
        darkTop: hex(0x171C15), darkBottom: hex(0x0B0E0A),
        strength: (light: 0.9, dark: 0.86),
        swatchColors: [mid, darkMid]
    )

    /// A panel's fill: pale into sage (light), near-black into deep sage (dark), top to bottom.
    public static func panel(_ scheme: ColorScheme) -> LinearGradient {
        let (top, bottom) = scheme == .dark ? (darkest, darkMid) : (pale, mid)
        return LinearGradient(stops: [
            .init(color: top, location: 0),
            .init(color: top.mix(with: bottom, by: 0.25), location: 0.3),
            .init(color: top.mix(with: bottom, by: 0.55), location: 0.55),
            .init(color: top.mix(with: bottom, by: 0.78), location: 0.72),
            .init(color: bottom, location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }

    /// Text on a panel: near-black on light panels, white on dark ones.
    public static func panelText(_ scheme: ColorScheme) -> Color { scheme == .dark ? .white : ink }

    /// A pill button's fill: black with white text in light mode, pale sage with black text in dark mode.
    public static func pill(_ scheme: ColorScheme) -> (fill: Color, text: Color) {
        scheme == .dark ? (pale, ink) : (ink, .white)
    }

    /// The pill in any Space: Sage's in a Sage window, plain ink and white elsewhere (Sage's shapes are Wisp's style
    /// everywhere; only its colors follow the Space).
    public static func pill(_ scheme: ColorScheme, sage: Bool) -> (fill: Color, text: Color) {
        if sage { return pill(scheme) }
        return scheme == .dark ? (.white.opacity(0.92), .black) : (WispPalette.ink, .white)
    }

    static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    private static func adaptive(_ name: String, light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: name) { appearance in
            let value = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        })
    }
}

/// A Sage panel behind any content: the gradient, 12 pt corners, a hairline edge and the panel's text color.
public struct WispSagePanel: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var scheme

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .foregroundStyle(WispSage.panelText(scheme))
            .background {
                shape.fill(WispSage.panel(scheme))
                    .overlay {
                        shape.strokeBorder(scheme == .dark ? WispSage.glow.opacity(0.12) : WispSage.ink.opacity(0.06),
                                           lineWidth: 1)
                    }
            }
    }
}

public extension View {
    /// Puts the content on a Sage panel (`WispSagePanel`).
    func wispSagePanel(cornerRadius: CGFloat = 12) -> some View {
        modifier(WispSagePanel(cornerRadius: cornerRadius))
    }
}

/// A big figure in Sage's style: regular weight, tightly tracked, the decimals or unit in the accent.
///
/// Why: figures are the start page's headline in the Sage design ("2,140 blocked", "1.84 GB"); one view keeps
/// their size, tracking and two-tone tail the same everywhere.
public struct WispFigure: View {
    let main: String
    let tail: String
    let size: CGFloat

    public init(_ main: String, tail: String = "", size: CGFloat = 32) {
        self.main = main
        self.tail = tail
        self.size = size
    }

    public var body: some View {
        (Text(main) + Text(tail).foregroundStyle(WispSage.figureAccent))
            .font(.system(size: size, weight: .regular))
            .tracking(-0.04 * size)
            .monospacedDigit()
            .lineLimit(1)
            .contentTransition(.numericText())
            .accessibilityLabel(main + tail)
    }
}

// MARK: - Sage across Wisp's own screens

public extension WispSage {
    /// A grouped card (a Settings section, a list): white on the light page, a lifted near-black in dark mode.
    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? hex(0x171B15) : Color.white.opacity(0.92)
    }

    /// The hairline around cards and pages.
    static func edge(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.07) : ink.opacity(0.07)
    }

    /// The sheet behind Wisp's own pages (Settings, History, Activity Monitor…): a breath of sage, not plain white.
    static func page(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? hex(0x0E110C) : hex(0xF8FAF4)
    }

    /// A selected row's fill in lists and Settings' sections.
    static func selection(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? glow.opacity(0.13) : deep.opacity(0.11)
    }
}

public extension EnvironmentValues {
    /// True in a window whose Space is Sage: Wisp's shared controls, cards and pages draw in Sage's style
    /// (pill buttons, sage selection, Sage cards and page). Set once on the window's root.
    @Entry var wispSage: Bool = false
}

/// A page or screen title: Sage's regular, tightly tracked heading in a Sage window, the brand's expanded type
/// otherwise.
public struct WispPageTitle: View {
    let title: String
    let size: CGFloat

    public init(_ title: String, size: CGFloat = 20) {
        self.title = title
        self.size = size
    }

    public var body: some View {
        Text(title).wispTitleFont(size)
    }
}

/// Titles in Wisp's type: plain and tightly tracked (`Font.wispTitle` plus tracking), in every Space and window.
public struct WispTitleFont: ViewModifier {
    let size: CGFloat

    public func body(content: Content) -> some View {
        content.font(.wispTitle(size)).tracking(-0.035 * size * 1.1)
    }
}

public extension View {
    /// A title in Wisp's type (`WispTitleFont`). Prefer it to `.font(.wispTitle(_:))`, which can't track tight.
    func wispTitleFont(_ size: CGFloat) -> some View {
        modifier(WispTitleFont(size: size))
    }
}
