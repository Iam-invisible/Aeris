import AppKit
import DesignSystem
import SwiftUI

/// Draws a mod's artwork on a 320 × 200 stage: boxes, lines of "text", symbols and little windows, at a moment in
/// time (`t`, seconds).
///
/// Why a pen over raw `GraphicsContext`: the store has an illustration per mod, and each should read as a short
/// list of what's in the picture. Everything is vector and drawn from `t`, so a still costs one drawing and no
/// images ship with Wisp.
struct ScenePen {
    var context: GraphicsContext
    let t: Double

    static let stage = CGSize(width: 320, height: 200)
    /// The moment stills are drawn at: every effect is fully showing.
    static let posterTime = 3.5

    // MARK: Colors (ink on neutral; color only where the mod is about color)

    static let ink = WispPalette.ink
    /// A window or card in the picture: white in light mode, lifted gray in dark.
    static let sheet = Color(nsColor: NSColor(name: "ModSceneSheet") { appearance in
        NSColor(white: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.17 : 1, alpha: 1)
    })
    static func gray(_ opacity: Double) -> Color { ink.opacity(opacity) }

    // MARK: Time

    /// 0 → 1 → 0 every six seconds: up around second one, held, back down at the end. 1 at `posterTime`.
    var on: Double { Self.ramp(phase(6), 1, 1.9) - Self.ramp(phase(6), 5.2, 5.9) }

    func phase(_ period: Double) -> Double { t.truncatingRemainder(dividingBy: period) }

    /// Which of `count` things has its turn now, `seconds` each.
    func turn(_ count: Int, every seconds: Double) -> Int { Int(t / seconds) % count }

    /// A smooth 0 → 1 while `value` goes from `start` to `end`.
    static func ramp(_ value: Double, _ start: Double, _ end: Double) -> Double {
        let x = min(max((value - start) / (end - start), 0), 1)
        return x * x * (3 - 2 * x)
    }

    // MARK: Pens for parts of the picture

    func faded(_ opacity: Double) -> ScenePen {
        var pen = self
        pen.context.opacity *= min(max(opacity, 0), 1)
        return pen
    }

    /// Moves the origin to (x, y), then turns and scales around it.
    func at(_ x: CGFloat, _ y: CGFloat, scale: CGFloat = 1, stretch: CGFloat = 1, degrees: Double = 0) -> ScenePen {
        var pen = self
        pen.context.translateBy(x: x, y: y)
        if degrees != 0 { pen.context.rotate(by: .degrees(degrees)) }
        if scale != 1 || stretch != 1 { pen.context.scaleBy(x: scale * stretch, y: scale) }
        return pen
    }

    func clipped(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> ScenePen {
        var pen = self
        pen.context.clip(to: Self.rounded(x, y, w, h, r))
        return pen
    }

    // MARK: Marks

    private static func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: max(w, 0), height: max(h, 0)), cornerRadius: r, style: .continuous)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 4, _ color: Color) {
        context.fill(Self.rounded(x, y, w, h, r), with: .color(color))
    }

    func outline(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 4, width: CGFloat = 1, _ color: Color,
                 dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        context.stroke(Self.rounded(x, y, w, h, r), with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, dash: dash, dashPhase: dashPhase))
    }

    /// A card floating over the picture, with a soft shadow.
    func card(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 10, _ color: Color = ScenePen.sheet) {
        var shadowed = context
        shadowed.addFilter(.shadow(color: .black.opacity(0.18), radius: 9, y: 4))
        shadowed.fill(Self.rounded(x, y, w, h, r), with: .color(color))
        outline(x, y, w, h, r: r, width: 0.7, Self.gray(0.1))
    }

    /// A line of text, standing in for words.
    func line(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ opacity: Double = 0.28, h: CGFloat = 5) {
        box(x, y, w, h, r: h / 2, Self.gray(opacity))
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }

    /// A ring from the top, filled to `value` (0–1).
    func ring(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ value: Double = 1, width: CGFloat, _ color: Color) {
        var path = Path()
        path.addArc(center: CGPoint(x: x, y: y), radius: radius, startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * value), clockwise: false)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    func stroke(_ color: Color, width: CGFloat = 2, dash: [CGFloat] = [], dashPhase: CGFloat = 0, _ build: (inout Path) -> Void) {
        var path = Path()
        build(&path)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round,
                                                                    dash: dash, dashPhase: dashPhase))
    }

    func text(_ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, weight: Font.Weight = .semibold,
              design: Font.Design = .default, tracking: CGFloat = 0, _ color: Color = ScenePen.ink, anchor: UnitPoint = .leading) {
        context.draw(Text(string).font(.system(size: size, weight: weight, design: design)).tracking(tracking).foregroundStyle(color),
                     at: CGPoint(x: x, y: y), anchor: anchor)
    }

    func symbol(_ name: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, weight: Font.Weight = .medium, _ color: Color = ScenePen.ink) {
        context.draw(Text(Image(systemName: name)).font(.system(size: size, weight: weight)).foregroundStyle(color),
                     at: CGPoint(x: x, y: y), anchor: .center)
    }

    /// A browser window running off the bottom of the picture. Returns a pen for its page: 240 × 154, clipped.
    @discardableResult
    func window(_ sheet: Color = ScenePen.sheet) -> ScenePen {
        card(40, 26, 240, 200, r: 13, sheet)
        for i in 0..<3 { dot(54 + CGFloat(i) * 9, 37, 2.6, Self.gray(0.18)) }
        box(120, 32.5, 80, 9, r: 4.5, Self.gray(0.07))
        return clipped(40, 46, 240, 160).at(40, 46)
    }

    /// The mouse pointer, its tip at (x, y).
    func pointer(_ x: CGFloat, _ y: CGFloat) {
        let pen = at(x, y, scale: 1.15)
        var path = Path()
        path.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 15), CGPoint(x: 3.6, y: 11.8), CGPoint(x: 6.2, y: 17.4),
                       CGPoint(x: 8.8, y: 16.2), CGPoint(x: 6.3, y: 10.8), CGPoint(x: 11, y: 10.6)])
        path.closeSubpath()
        pen.context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
        pen.context.fill(path, with: .color(.black))
    }
}

/// Repeatable scatter (raindrops, stars, grass): the same number for the same seed, 0–1.
func sceneScatter(_ seed: Int, _ salt: Int = 0) -> Double {
    var x = UInt64(truncatingIfNeeded: seed &* 73_856_093 ^ salt &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    return Double((x ^ (x >> 31)) % 10_000) / 10_000
}
