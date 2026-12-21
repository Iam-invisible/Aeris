import SwiftUI

/// Wisp's own icons: rounded, even strokes with a little of the gust in them (arrows with a lifting tail, a
/// sidebar split that bends like a breeze). Used for the window's buttons and as Space icons.
///
/// Why drawn shapes and not an icon font or images: they cost nothing to load, stay sharp at any size, take
/// the current foreground style like SF Symbols do, and give Wisp a look no other app has.
/// Space icons are saved by `spaceName` ("wisp.leaf"), next to the SF Symbol names older Spaces use.
public enum WispIcon: String, CaseIterable, Sendable {
    // Window buttons
    case sidebar, tabBar, back, forward, reload, stop, newTab, settings, overview, downloads, shields, shieldsOff
    // Tab list
    case folder, disclosure
    // Space icons
    case home, work, study, code, music, compass, bag, heart, spark, leaf, cloud, sun, moon, wave, dice, coffee

    /// Icons offered for Spaces.
    public static let spaceIcons: [WispIcon] = [
        .home, .work, .study, .code, .music, .compass, .bag, .heart, .spark, .leaf, .cloud, .sun, .moon, .wave,
        .dice, .coffee,
    ]

    /// The name stored for a Space that uses this icon.
    public var spaceName: String { "wisp.\(rawValue)" }

    /// The icon for a stored Space icon name, or nil when it's an SF Symbol name.
    /// A Space's saved icon name: "wisp.x", or one of the SF Symbols Spaces were saved with before Wisp had its
    /// own icons (so older Spaces get the new look too). nil for any other symbol, which then draws as itself.
    public init?(spaceName: String) {
        if spaceName.hasPrefix("wisp.") {
            self.init(rawValue: String(spaceName.dropFirst(5)))
            return
        }
        let base = spaceName.hasSuffix(".fill") ? String(spaceName.dropLast(5)) : spaceName
        guard let icon = Self.legacySymbols[base] else { return nil }
        self = icon
    }

    /// The SF Symbols older Spaces used (without ".fill"), and the Wisp icon that replaces each.
    static let legacySymbols: [String: WispIcon] = [
        "house": .home, "briefcase": .work, "book": .study, "graduationcap": .study,
        "chevron.left.forwardslash.chevron.right": .code, "music.note": .music, "safari": .compass,
        "globe": .compass, "bag": .bag, "cart": .bag, "heart": .heart, "star": .spark, "sparkles": .spark,
        "sparkle": .spark, "leaf": .leaf, "cloud": .cloud, "sun.max": .sun, "moon": .moon, "water.waves": .wave,
        "dice": .dice, "cup.and.saucer": .coffee,
    ]

    /// A short spoken name, for VoiceOver and tooltips.
    public var displayName: String {
        switch self {
        case .sidebar: "Sidebar"
        case .tabBar: "Tab bar"
        case .back: "Back"
        case .forward: "Forward"
        case .reload: "Reload"
        case .stop: "Stop"
        case .newTab: "New tab"
        case .settings: "Settings"
        case .overview: "All tabs"
        case .downloads: "Downloads"
        case .shields: "Shields"
        case .shieldsOff: "Shields off"
        case .folder: "Folder"
        case .disclosure: "Show more"
        case .home: "Home"
        case .work: "Work"
        case .study: "Study"
        case .code: "Code"
        case .music: "Music"
        case .compass: "Travel"
        case .bag: "Shopping"
        case .heart: "Heart"
        case .spark: "Spark"
        case .leaf: "Leaf"
        case .cloud: "Cloud"
        case .sun: "Sun"
        case .moon: "Moon"
        case .wave: "Wave"
        case .dice: "Games"
        case .coffee: "Coffee"
        }
    }
}

/// One icon drawn at a size, in the current foreground style.
public struct WispIconView: View {
    let icon: WispIcon
    let size: CGFloat
    let weight: CGFloat

    /// `weight` scales the stroke (1 = regular, about SF Symbols' semibold at small sizes).
    public init(_ icon: WispIcon, size: CGFloat = 15, weight: CGFloat = 1) {
        self.icon = icon
        self.size = size
        self.weight = weight
    }

    public var body: some View {
        let line = max(1.1, size * 0.095 * weight)
        ZStack {
            WispIconShape(icon: icon, part: .stroke)
                .stroke(style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
            WispIconShape(icon: icon, part: .fill)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The geometry of each icon in a unit square (0…1, y down): a stroked part and an optional filled part.
public struct WispIconShape: Shape {
    public enum Part: Sendable { case stroke, fill }
    let icon: WispIcon
    let part: Part

    public init(icon: WispIcon, part: Part) {
        self.icon = icon
        self.part = part
    }

    public func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height)
        let ox = rect.midX - s / 2, oy = rect.midY - s / 2
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: ox + x * s, y: oy + y * s, width: w * s, height: h * s)
        }
        func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            p.addRoundedRect(in: box(x, y, w, h), cornerSize: CGSize(width: r * s, height: r * s), style: .continuous)
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
            p.addEllipse(in: box(x - r, y - r, r * 2, r * 2))
        }
        func line(_ points: (CGFloat, CGFloat)...) {
            p.move(to: pt(points[0].0, points[0].1))
            for point in points.dropFirst() { p.addLine(to: pt(point.0, point.1)) }
        }
        func curve(_ from: (CGFloat, CGFloat), _ c1: (CGFloat, CGFloat), _ c2: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat)) {
            p.move(to: pt(from.0, from.1))
            p.addCurve(to: pt(to.0, to.1), control1: pt(c1.0, c1.1), control2: pt(c2.0, c2.1))
        }

        switch (icon, part) {
        // MARK: Window buttons
        case (.sidebar, .stroke):
            round(0.1, 0.18, 0.8, 0.64, 0.17)
            curve((0.4, 0.2), (0.36, 0.4), (0.44, 0.6), (0.4, 0.8))
        case (.tabBar, .stroke):
            round(0.1, 0.18, 0.8, 0.64, 0.17)
            curve((0.12, 0.42), (0.36, 0.36), (0.62, 0.46), (0.88, 0.4))
        case (.back, .stroke):
            line((0.44, 0.26), (0.2, 0.5), (0.44, 0.74))
            curve((0.21, 0.5), (0.46, 0.5), (0.6, 0.38), (0.84, 0.42))
        case (.forward, .stroke):
            line((0.56, 0.26), (0.8, 0.5), (0.56, 0.74))
            curve((0.79, 0.5), (0.54, 0.5), (0.4, 0.38), (0.16, 0.42))
        case (.reload, .stroke):
            // Around from the upper right, through the bottom, to the upper left; the head points on clockwise.
            p.addArc(center: pt(0.5, 0.52), radius: 0.32 * s, startAngle: .degrees(-35), endAngle: .degrees(255),
                     clockwise: false)
            line((0.29, 0.15), (0.43, 0.21), (0.36, 0.35))
        case (.stop, .stroke):
            line((0.28, 0.28), (0.72, 0.72))
            line((0.72, 0.28), (0.28, 0.72))
        case (.newTab, .stroke):
            line((0.5, 0.2), (0.5, 0.8))
            line((0.2, 0.5), (0.8, 0.5))
        case (.settings, .stroke):
            line((0.14, 0.33), (0.86, 0.33))
            line((0.14, 0.67), (0.86, 0.67))
        case (.settings, .fill):
            circle(0.36, 0.33, 0.12)
            circle(0.65, 0.67, 0.12)
        case (.overview, .stroke):
            round(0.14, 0.14, 0.3, 0.3, 0.1)
            round(0.56, 0.14, 0.3, 0.3, 0.1)
            round(0.14, 0.56, 0.3, 0.3, 0.1)
            round(0.56, 0.56, 0.3, 0.3, 0.1)
        case (.downloads, .stroke):
            line((0.5, 0.14), (0.5, 0.58))
            line((0.32, 0.42), (0.5, 0.6), (0.68, 0.42))
            p.move(to: pt(0.16, 0.64))
            p.addLine(to: pt(0.16, 0.74))
            p.addQuadCurve(to: pt(0.26, 0.85), control: pt(0.16, 0.85))
            p.addLine(to: pt(0.74, 0.85))
            p.addQuadCurve(to: pt(0.84, 0.74), control: pt(0.84, 0.85))
            p.addLine(to: pt(0.84, 0.64))
        case (.shields, .stroke), (.shieldsOff, .stroke):
            p.move(to: pt(0.5, 0.12))
            p.addCurve(to: pt(0.84, 0.24), control1: pt(0.62, 0.2), control2: pt(0.74, 0.23))
            p.addLine(to: pt(0.84, 0.48))
            p.addCurve(to: pt(0.5, 0.9), control1: pt(0.84, 0.7), control2: pt(0.68, 0.82))
            p.addCurve(to: pt(0.16, 0.48), control1: pt(0.32, 0.82), control2: pt(0.16, 0.7))
            p.addLine(to: pt(0.16, 0.24))
            p.addCurve(to: pt(0.5, 0.12), control1: pt(0.26, 0.23), control2: pt(0.38, 0.2))
            p.closeSubpath()
            if icon == .shields {
                curve((0.34, 0.54), (0.42, 0.44), (0.56, 0.6), (0.67, 0.46))
            } else {
                line((0.12, 0.1), (0.88, 0.9))
            }

        // MARK: Tab list
        case (.folder, .stroke):
            // A rounded folder with the wind line across it.
            p.move(to: pt(0.12, 0.36))
            p.addLine(to: pt(0.12, 0.28))
            p.addQuadCurve(to: pt(0.2, 0.2), control: pt(0.12, 0.2))
            p.addLine(to: pt(0.37, 0.2))
            p.addQuadCurve(to: pt(0.45, 0.26), control: pt(0.42, 0.2))
            p.addLine(to: pt(0.47, 0.3))
            p.addLine(to: pt(0.8, 0.3))
            p.addQuadCurve(to: pt(0.88, 0.38), control: pt(0.88, 0.3))
            p.addLine(to: pt(0.88, 0.72))
            p.addQuadCurve(to: pt(0.8, 0.8), control: pt(0.88, 0.8))
            p.addLine(to: pt(0.2, 0.8))
            p.addQuadCurve(to: pt(0.12, 0.72), control: pt(0.12, 0.8))
            p.closeSubpath()
            curve((0.27, 0.59), (0.4, 0.5), (0.56, 0.65), (0.73, 0.55))
        case (.disclosure, .stroke):
            line((0.4, 0.26), (0.64, 0.5), (0.4, 0.74))

        // MARK: Space icons
        case (.home, .stroke):
            line((0.12, 0.5), (0.5, 0.17), (0.88, 0.5))
            p.move(to: pt(0.24, 0.42))
            p.addLine(to: pt(0.24, 0.76))
            p.addQuadCurve(to: pt(0.32, 0.85), control: pt(0.24, 0.85))
            p.addLine(to: pt(0.68, 0.85))
            p.addQuadCurve(to: pt(0.76, 0.76), control: pt(0.76, 0.85))
            p.addLine(to: pt(0.76, 0.42))
            curve((0.42, 0.85), (0.42, 0.66), (0.58, 0.66), (0.58, 0.85))
        case (.work, .stroke):
            round(0.12, 0.32, 0.76, 0.5, 0.12)
            p.move(to: pt(0.36, 0.32))
            p.addLine(to: pt(0.36, 0.24))
            p.addQuadCurve(to: pt(0.42, 0.17), control: pt(0.36, 0.17))
            p.addLine(to: pt(0.58, 0.17))
            p.addQuadCurve(to: pt(0.64, 0.24), control: pt(0.64, 0.17))
            p.addLine(to: pt(0.64, 0.32))
            curve((0.12, 0.54), (0.36, 0.6), (0.64, 0.6), (0.88, 0.54))
        case (.study, .stroke):
            p.move(to: pt(0.5, 0.28))
            p.addCurve(to: pt(0.1, 0.24), control1: pt(0.38, 0.18), control2: pt(0.2, 0.18))
            p.addLine(to: pt(0.1, 0.78))
            p.addCurve(to: pt(0.5, 0.82), control1: pt(0.2, 0.72), control2: pt(0.38, 0.72))
            p.addCurve(to: pt(0.9, 0.78), control1: pt(0.62, 0.72), control2: pt(0.8, 0.72))
            p.addLine(to: pt(0.9, 0.24))
            p.addCurve(to: pt(0.5, 0.28), control1: pt(0.8, 0.18), control2: pt(0.62, 0.18))
            line((0.5, 0.28), (0.5, 0.8))
        case (.code, .stroke):
            line((0.32, 0.28), (0.12, 0.5), (0.32, 0.72))
            line((0.68, 0.28), (0.88, 0.5), (0.68, 0.72))
            line((0.56, 0.2), (0.44, 0.8))
        case (.music, .stroke):
            line((0.38, 0.72), (0.38, 0.22), (0.82, 0.14), (0.82, 0.64))
        case (.music, .fill):
            circle(0.27, 0.73, 0.13)
            circle(0.71, 0.65, 0.13)
        case (.compass, .stroke):
            circle(0.5, 0.5, 0.38)
            line((0.64, 0.36), (0.44, 0.44), (0.36, 0.64), (0.56, 0.56), (0.64, 0.36))
        case (.bag, .stroke):
            p.move(to: pt(0.2, 0.34))
            p.addLine(to: pt(0.8, 0.34))
            p.addLine(to: pt(0.86, 0.78))
            p.addQuadCurve(to: pt(0.76, 0.88), control: pt(0.87, 0.88))
            p.addLine(to: pt(0.24, 0.88))
            p.addQuadCurve(to: pt(0.14, 0.78), control: pt(0.13, 0.88))
            p.closeSubpath()
            curve((0.36, 0.46), (0.36, 0.1), (0.64, 0.1), (0.64, 0.46))
        case (.heart, .stroke):
            p.move(to: pt(0.5, 0.84))
            p.addCurve(to: pt(0.1, 0.38), control1: pt(0.3, 0.7), control2: pt(0.1, 0.56))
            p.addCurve(to: pt(0.5, 0.28), control1: pt(0.1, 0.14), control2: pt(0.4, 0.12))
            p.addCurve(to: pt(0.9, 0.38), control1: pt(0.6, 0.12), control2: pt(0.9, 0.14))
            p.addCurve(to: pt(0.5, 0.84), control1: pt(0.9, 0.56), control2: pt(0.7, 0.7))
            p.closeSubpath()
        case (.spark, .stroke):
            p.move(to: pt(0.44, 0.1))
            p.addQuadCurve(to: pt(0.78, 0.44), control: pt(0.5, 0.38))
            p.addQuadCurve(to: pt(0.44, 0.78), control: pt(0.5, 0.5))
            p.addQuadCurve(to: pt(0.1, 0.44), control: pt(0.38, 0.5))
            p.addQuadCurve(to: pt(0.44, 0.1), control: pt(0.38, 0.38))
            p.closeSubpath()
        case (.spark, .fill):
            circle(0.78, 0.8, 0.08)
        case (.leaf, .stroke):
            p.move(to: pt(0.16, 0.84))
            p.addCurve(to: pt(0.84, 0.16), control1: pt(0.14, 0.4), control2: pt(0.4, 0.16))
            p.addCurve(to: pt(0.16, 0.84), control1: pt(0.84, 0.6), control2: pt(0.6, 0.86))
            curve((0.16, 0.84), (0.36, 0.6), (0.5, 0.5), (0.62, 0.38))
        case (.cloud, .stroke):
            p.move(to: pt(0.28, 0.76))
            p.addCurve(to: pt(0.24, 0.46), control1: pt(0.06, 0.76), control2: pt(0.06, 0.46))
            p.addCurve(to: pt(0.62, 0.34), control1: pt(0.28, 0.24), control2: pt(0.54, 0.18))
            p.addCurve(to: pt(0.74, 0.76), control1: pt(0.94, 0.32), control2: pt(0.98, 0.76))
            p.closeSubpath()
        case (.sun, .stroke):
            circle(0.5, 0.5, 0.18)
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4
                let (c, sn) = (CGFloat(cos(angle)), CGFloat(sin(angle)))
                line((0.5 + c * 0.32, 0.5 + sn * 0.32), (0.5 + c * 0.42, 0.5 + sn * 0.42))
            }
        case (.moon, .stroke):
            p.move(to: pt(0.62, 0.12))
            p.addCurve(to: pt(0.88, 0.64), control1: pt(0.5, 0.42), control2: pt(0.66, 0.68))
            p.addCurve(to: pt(0.62, 0.12), control1: pt(0.74, 0.98), control2: pt(0.02, 0.86))
            p.closeSubpath()
        case (.wave, .stroke):
            curve((0.1, 0.4), (0.3, 0.24), (0.42, 0.56), (0.62, 0.4))
            curve((0.62, 0.4), (0.72, 0.32), (0.8, 0.32), (0.9, 0.38))
            curve((0.1, 0.66), (0.3, 0.5), (0.42, 0.82), (0.62, 0.66))
            curve((0.62, 0.66), (0.72, 0.58), (0.8, 0.58), (0.9, 0.64))
        case (.dice, .stroke):
            round(0.14, 0.14, 0.72, 0.72, 0.18)
        case (.dice, .fill):
            circle(0.34, 0.34, 0.065)
            circle(0.5, 0.5, 0.065)
            circle(0.66, 0.66, 0.065)
        case (.coffee, .stroke):
            p.move(to: pt(0.14, 0.4))
            p.addLine(to: pt(0.7, 0.4))
            p.addLine(to: pt(0.7, 0.66))
            p.addQuadCurve(to: pt(0.52, 0.86), control: pt(0.7, 0.86))
            p.addLine(to: pt(0.32, 0.86))
            p.addQuadCurve(to: pt(0.14, 0.66), control: pt(0.14, 0.86))
            p.closeSubpath()
            p.move(to: pt(0.7, 0.46))
            p.addCurve(to: pt(0.7, 0.7), control1: pt(0.92, 0.44), control2: pt(0.92, 0.7))
            curve((0.34, 0.3), (0.3, 0.24), (0.38, 0.2), (0.34, 0.12))
            curve((0.5, 0.3), (0.46, 0.24), (0.54, 0.2), (0.5, 0.12))
        default:
            break
        }
        return p
    }
}

/// A Space's icon: Wisp's own drawing for "wisp." names, or the SF Symbol older Spaces were saved with.
/// `size` matches the point size you'd give the symbol; Wisp icons are drawn a little larger to match.
public struct SpaceIconView: View {
    let name: String
    let size: CGFloat

    public init(_ name: String, size: CGFloat) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        if let icon = WispIcon(spaceName: name) {
            WispIconView(icon, size: size * 1.3, weight: 1.1)
        } else {
            Image(systemName: name).font(.system(size: size, weight: .semibold))
        }
    }

    /// An SF Symbol for places that can only show symbols (menus): the closest match to a Wisp icon.
    public static func menuSymbol(for name: String) -> String {
        guard let icon = WispIcon(spaceName: name) else { return name }
        return switch icon {
        case .home: "house.fill"
        case .work: "briefcase.fill"
        case .study: "book.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .music: "music.note"
        case .compass: "safari"
        case .bag: "bag.fill"
        case .heart: "heart.fill"
        case .spark: "sparkle"
        case .leaf: "leaf.fill"
        case .cloud: "cloud.fill"
        case .sun: "sun.max.fill"
        case .moon: "moon.fill"
        case .wave: "water.waves"
        case .dice: "dice.fill"
        case .coffee: "cup.and.saucer.fill"
        default: "circle.fill"
        }
    }
}
