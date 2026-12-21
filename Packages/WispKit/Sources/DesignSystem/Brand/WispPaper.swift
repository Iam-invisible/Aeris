import AppKit
import BrowserCore
import SwiftUI

/// The paper a place is drawn on: warm lined paper for Study, graph paper for Dev, plain warm paper with wind lines
/// for Everyday, each with a warm charcoal version at night, plus the highlighter that marks the selected tab.
///
/// Why: Wisp looked like every other Arc-style browser (glass sidebar, Spaces). Paper is Wisp's own: it says
/// "notebook" to a student, "workbench" to a dev, and it is cheaper than glass (a flat fill instead of a
/// behind-window blur the window server has to keep compositing). Places pick the paper (`SpacePlace`); the
/// Space's color only tints the highlighter, so every place still reads as Wisp. See DECISIONS.md "Places".
public struct WispPaper: Equatable, Sendable {
    public var place: SpacePlace
    /// The Space's color: Black & white uses the place's own highlighter.
    public var spaceColor: SpaceColor

    public init(place: SpacePlace, spaceColor: SpaceColor) {
        self.place = place
        self.spaceColor = spaceColor
    }

    /// Everyday paper in a Sage Space takes Sage's tint (DECISIONS.md "Sage"): the design is Wisp's look, and
    /// Everyday is the place most Spaces are.
    public var isSage: Bool { place == .everyday && spaceColor == .sage }

    /// The window around the page (sidebar, tab bar, margins).
    public func desk(_ scheme: ColorScheme) -> Color {
        if isSage { return scheme == .dark ? Self.rgb(0x121610) : Self.rgb(0xECF0E5) }
        return switch (place, scheme) {
        case (.study, .dark): Self.rgb(0x1C1A16)
        case (.study, _): Self.rgb(0xF3EEE3)
        case (.dev, .dark): Self.rgb(0x191714)
        case (.dev, _): Self.rgb(0xEFEDE7)
        case (.everyday, .dark): Self.rgb(0x1B1A17)
        case (.everyday, _): Self.rgb(0xF5F3EE)
        }
    }

    /// The sheet itself: the start page and Wisp's own pages.
    public func sheet(_ scheme: ColorScheme) -> Color {
        if isSage { return scheme == .dark ? Self.rgb(0x0D100B) : Self.rgb(0xF8FAF4) }
        return switch (place, scheme) {
        case (.study, .dark): Self.rgb(0x171512)
        case (.study, _): Self.rgb(0xFBF8F1)
        case (.dev, .dark): Self.rgb(0x141310)
        case (.dev, _): Self.rgb(0xF8F7F3)
        case (.everyday, .dark): Self.rgb(0x161513)
        case (.everyday, _): Self.rgb(0xFAF9F6)
        }
    }

    /// Rules, grid lines and wind lines.
    public func rule(_ scheme: ColorScheme) -> Color {
        if isSage { return scheme == .dark ? WispSage.glow.opacity(0.09) : WispSage.deep.opacity(0.12) }
        return switch (place, scheme) {
        case (.study, .dark): Color.white.opacity(0.055)
        case (.study, _): Self.rgb(0xE8E0CF)
        case (.dev, .dark): Color.white.opacity(0.045)
        case (.dev, _): Self.rgb(0xE3DFD5)
        case (.everyday, .dark): Color.white.opacity(0.10)
        case (.everyday, _): Color.black.opacity(0.09)
        }
    }

    /// The red margin line on lined paper.
    public func margin(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Self.rgb(0xB4574A).opacity(0.45) : Self.rgb(0xF0B9AD)
    }

    /// Ink on the paper: hand-written tips and the paper's own accents.
    public func ink(_ scheme: ColorScheme) -> Color {
        switch place {
        case .study: scheme == .dark ? Self.rgb(0x8DB4FF) : Self.rgb(0x2A5FD4)
        case .dev: scheme == .dark ? Self.rgb(0x6BE3B0) : Self.rgb(0x13805A)
        case .everyday: scheme == .dark ? Color.white.opacity(0.8) : Color.black.opacity(0.75)
        }
    }

    /// The marker swipe behind the selected tab.
    public var highlighter: Color {
        guard spaceColor == .breeze else {
            let theme = WispTheme.space(spaceColor)
            return theme.top.mix(with: theme.bottom, by: 0.35)
        }
        return switch place {
        case .study: Self.rgb(0xFFE45C)
        case .dev: Self.rgb(0x6BE3B0)
        case .everyday: Self.rgb(0xA9D4FF)
        }
    }

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}

public extension EnvironmentValues {
    /// The paper the window is drawn on, or nil for the classic (glass) look and private windows.
    @Entry var wispPaper: WispPaper?
}

/// The paper's pattern: rules and a margin (Study), a grid (Dev), or a few wind lines (Everyday).
///
/// Why: one static `Canvas` pass, no images, so it costs nothing to keep on screen and never animates.
public struct WispPaperPattern: View {
    let paper: WispPaper
    /// Where the margin line sits on lined paper (nil: no margin).
    let marginX: CGFloat?
    /// The first rule's distance from the top, so rules can line up with text.
    let firstRule: CGFloat
    @Environment(\.colorScheme) private var scheme

    public init(paper: WispPaper, marginX: CGFloat? = 64, firstRule: CGFloat = 40) {
        self.paper = paper
        self.marginX = marginX
        self.firstRule = firstRule
    }

    public var body: some View {
        let rule = paper.rule(scheme)
        let margin = paper.margin(scheme)
        Canvas { context, size in
            switch paper.place {
            case .study:
                var lines = Path()
                var y = firstRule
                while y < size.height {
                    lines.move(to: CGPoint(x: 0, y: y.rounded() + 0.5))
                    lines.addLine(to: CGPoint(x: size.width, y: y.rounded() + 0.5))
                    y += 30
                }
                context.stroke(lines, with: .color(rule), lineWidth: 1)
                if let marginX {
                    var line = Path()
                    line.move(to: CGPoint(x: marginX, y: 0))
                    line.addLine(to: CGPoint(x: marginX, y: size.height))
                    context.stroke(line, with: .color(margin), lineWidth: 1.5)
                }
            case .dev:
                var grid = Path()
                let step: CGFloat = 22
                var x: CGFloat = 0
                while x < size.width { grid.move(to: CGPoint(x: x + 0.5, y: 0)); grid.addLine(to: CGPoint(x: x + 0.5, y: size.height)); x += step }
                var y: CGFloat = 0
                while y < size.height { grid.move(to: CGPoint(x: 0, y: y + 0.5)); grid.addLine(to: CGPoint(x: size.width, y: y + 0.5)); y += step }
                context.stroke(grid, with: .color(rule), lineWidth: 1)
            case .everyday:
                let lines = WispStreamlinesShape(count: 7).path(in: CGRect(origin: .zero, size: size))
                context.stroke(lines, with: .color(rule), lineWidth: 1.1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A highlighter stroke: a slightly uneven, slanted band, like a marker pulled across a line of text.
public struct WispHighlighterShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        // Inset top and bottom like a marker narrower than the line, with a skewed start and a ragged end.
        let r = rect.insetBy(dx: 1, dy: rect.height * 0.14)
        let slant = min(5, r.height * 0.25)
        var path = Path()
        path.move(to: CGPoint(x: r.minX + slant, y: r.minY + 1))
        path.addCurve(to: CGPoint(x: r.maxX - 3, y: r.minY),
                      control1: CGPoint(x: r.minX + r.width * 0.35, y: r.minY - 1.2),
                      control2: CGPoint(x: r.minX + r.width * 0.7, y: r.minY + 1.4))
        path.addQuadCurve(to: CGPoint(x: r.maxX - 1, y: r.midY), control: CGPoint(x: r.maxX + 1, y: r.minY + r.height * 0.2))
        path.addQuadCurve(to: CGPoint(x: r.maxX - 4, y: r.maxY - 1), control: CGPoint(x: r.maxX - 1, y: r.maxY))
        path.addCurve(to: CGPoint(x: r.minX + 1, y: r.maxY),
                      control1: CGPoint(x: r.minX + r.width * 0.65, y: r.maxY + 1.2),
                      control2: CGPoint(x: r.minX + r.width * 0.3, y: r.maxY - 1))
        path.addQuadCurve(to: CGPoint(x: r.minX + slant, y: r.minY + 1), control: CGPoint(x: r.minX - 1, y: r.midY))
        path.closeSubpath()
        return path
    }
}

