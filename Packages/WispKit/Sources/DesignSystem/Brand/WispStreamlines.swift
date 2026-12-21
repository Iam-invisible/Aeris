import SwiftUI

/// Thin wind lines flowing across a rectangle: Wisp's visual motif.
///
/// Why: a recognizable backdrop for brand moments (welcome, new tab, empty states) that's one static vector
/// path, so it costs nothing to keep on screen and needs no image. It never animates, so Reduce Motion and the
/// motion setting don't apply; in Lightweight Mode it's the same single path.
public struct WispStreamlinesShape: Shape {
    let count: Int

    public init(count: Int = 11) {
        self.count = max(2, count)
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        for index in 0..<count {
            let t = CGFloat(index) / CGFloat(count - 1)
            let y = rect.minY + rect.height * (0.12 + t * 0.80)
            // Each line bends a little differently, so they read as moving air rather than a grid.
            let lift = rect.height * 0.16 * (1 - t)
            let dip = rect.height * 0.14 * t
            path.move(to: CGPoint(x: rect.minX - 20, y: y + rect.height * 0.07))
            path.addCurve(to: CGPoint(x: rect.maxX + 20, y: y - rect.height * 0.09 + t * rect.height * 0.04),
                          control1: CGPoint(x: rect.minX + rect.width * 0.35, y: y - lift),
                          control2: CGPoint(x: rect.minX + rect.width * 0.62, y: y + dip))
        }
        return path
    }
}

/// The motif drawn as a faint backdrop in a tint (usually the window's accent).
public struct WispStreamlines: View {
    let tint: Color
    let count: Int
    let strength: Double
    @Environment(\.colorScheme) private var colorScheme

    /// `strength` scales the lines' opacity (1 = the welcome screen's; lower for busier places).
    public init(tint: Color, count: Int = 11, strength: Double = 1) {
        self.tint = tint
        self.count = count
        self.strength = strength
    }

    public var body: some View {
        WispStreamlinesShape(count: count)
            .stroke(tint.opacity((colorScheme == .dark ? 0.22 : 0.16) * strength), lineWidth: 1.2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A tint that blows in from the leading edge and fades out: the motif on the selected tab in the sidebar.
///
/// Why: the selection pill is the most-seen piece of chrome, so a touch of the brand there makes Wisp
/// recognizable at a glance. It's a plain gradient fill on the one selected row, so it costs nothing.
public struct WispBreezeWash: ShapeStyle {
    let tint: Color
    let strength: Double

    public init(tint: Color, strength: Double = 0.26) {
        self.tint = tint
        self.strength = strength
    }

    public func resolve(in environment: EnvironmentValues) -> LinearGradient {
        LinearGradient(stops: [.init(color: tint.opacity(strength), location: 0),
                               .init(color: tint.opacity(strength * 0.35), location: 0.35),
                               .init(color: tint.opacity(0), location: 0.75)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

/// The selected tab's pill: a soft white card in light mode (with a hairline and a whisper of shadow so it lifts off
/// a white window), a faint light fill in dark mode.
///
/// Why one view: the sidebar, the favorites and the compact tab bar draw the same selection and should never drift
/// apart. Solid, not tinted: the page is the colorful thing, the chrome stays calm.
public struct WispSelectionPill: View {
    let theme: WispTheme
    let cornerRadius: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    public init(theme: WispTheme, cornerRadius: CGFloat = 8) {
        self.theme = theme
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // Also on paper (Places): a slanted highlighter swipe was tried there and read as odd and hard to see.
        if colorScheme == .dark {
            shape.fill(Color.white.opacity(0.09))
        } else {
            shape
                .fill(Color.white.opacity(theme.isAiry ? 1 : 0.7))
                .overlay { shape.strokeBorder(Color.black.opacity(0.05), lineWidth: 0.5) }
                .wispShadow(radius: 1.5, y: 0.5, opacity: 0.07)
        }
    }
}
