import SwiftUI

/// A still landscape drawn at the pane's size. The valley leaves a quiet area around the search field.
/// Every detail is deterministic so resizing the window keeps the same tree line and reflections.
struct LakeBackdrop: View {
    let tint: Color
    let compact: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark
        Canvas(opaque: true) { context, size in
            guard size.width > 1, size.height > 1 else { return }
            // Keep the horizon clear of two rows of shortcuts in a split or short pane.
            let lift: CGFloat = compact ? 0.26 : 0
            context.translateBy(x: 0, y: size.height * lift)
            Lake(size: CGSize(width: size.width, height: size.height * (1 - lift)), night: night,
                 skyTop: -size.height * lift).draw(in: &context)
        }
        .overlay(tint.opacity(night ? 0.08 : 0.12))
        .accessibilityHidden(true)
    }
}

private struct Lake {
    let size: CGSize
    let night: Bool
    let skyTop: CGFloat
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    private var horizon: CGFloat { h * 0.829 }
    private var unit: CGFloat { min(w / 1060, h / 760) }
    private var sun: CGPoint { CGPoint(x: 0.795 * w, y: 0.615 * h) }

    private func color(_ day: UInt32, _ dark: UInt32) -> Color {
        let hex = night ? dark : day
        return Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    private func gradient(_ colors: [Color], _ top: CGFloat, _ bottom: CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: bottom))
    }

    func draw(in context: inout GraphicsContext) {
        let sky = [color(0xCADFD8, 0x09151C), color(0xE6F0E7, 0x142A32),
                   color(0xF8F6E9, 0x26414A), color(0xFFE6C4, 0x809894)]
        context.fill(Path(CGRect(x: 0, y: skyTop, width: w, height: h - skyTop)), with: gradient(sky, skyTop, horizon))
        celestial(in: &context)

        // Each profile runs from one edge to the other. Lighter bases give the ridges a layer of mist.
        ridge([54, 58, 61, 57, 65, 68, 64, 69, 65, 68, 66, 61, 64, 60, 65, 69, 66, 67, 60, 54, 58],
              top: color(0xA8BCAD, 0x354F5B), base: color(0xF7ECD0, 0x859A99), seed: 1, in: &context)
        ridge([59, 64, 66, 70, 69, 72, 71, 73, 70, 66, 71, 72, 74, 71, 73, 68, 70, 64, 61],
              top: color(0x799D93, 0x243F50), base: color(0xE0DDC1, 0x627E81), seed: 3, in: &context)
        ridge([65, 66, 72, 73, 76, 75, 77, 78, 75, 76, 73, 72, 74, 69, 67],
              top: color(0x4B7D70, 0x163441), base: color(0xBFD0B5, 0x506E75), seed: 6, in: &context)
        water(in: &context)
        shore(fromLeft: false, reach: 0.35, top: 0.69, foot: 0.852, trees: 12,
              ink: color(0x49776A, 0x15333C), mist: color(0x8BAE98, 0x34555D), in: &context)
        shore(fromLeft: true, reach: 0.43, top: 0.655, foot: 0.873, trees: 18,
              ink: color(0x326456, 0x112D36), mist: color(0x779B86, 0x294954), in: &context)
        shore(fromLeft: false, reach: 0.262, top: 0.764, foot: 0.934, trees: 36,
              ink: color(0x224C44, 0x0B202B), mist: color(0x477360, 0x17313A), in: &context)
        shore(fromLeft: true, reach: 0.223, top: 0.813, foot: 1.02, trees: 75,
              ink: color(0x163F38, 0x071820), mist: color(0x254E45, 0x0D242D), in: &context)
    }

    private func celestial(in context: inout GraphicsContext) {
        let glow = color(0xFFDD9A, 0xBFE8ED)
        let radius = min(0.08 * h, 38 * max(0.58, unit))
        let disc = CGRect(x: sun.x - radius, y: sun.y - radius, width: 2 * radius, height: 2 * radius)
        context.fill(Path(CGRect(x: 0, y: skyTop, width: w, height: h - skyTop)), with: .radialGradient(
            Gradient(colors: [glow.opacity(night ? 0.36 : 0.82), glow.opacity(0)]),
            center: sun, startRadius: radius, endRadius: radius * (night ? 4 : 7)))
        if night {
            var stars = Path()
            for i in 1...105 {
                let x = noise(i) * w
                let y = skyTop + noise(i + 415) * (h * 0.55 - skyTop)
                if abs(x / w - 0.5) < 0.29 && y > skyTop + h * 0.1 && i % 4 != 0 { continue }
                let r = 0.4 + 1.8 * noise(i + 24)
                stars.addEllipse(in: CGRect(x: x, y: y, width: r, height: r))
            }
            context.fill(stars, with: .color(.white.opacity(0.46)))
        }
        context.fill(Path(ellipseIn: disc), with: gradient([.white, color(0xFFF6CC, 0xC7E5DF)], disc.minY, disc.maxY))
        if !night {
            var birds = Path()
            for (x, y, scale) in [(0.177, 0.538, 8.0), (0.201, 0.512, 6.0), (0.213, 0.545, 4.0)] {
                let p = CGPoint(x: x * w, y: y * h)
                let span = scale * unit
                birds.move(to: CGPoint(x: p.x - span, y: p.y - span * 0.4))
                birds.addQuadCurve(to: p, control: CGPoint(x: p.x - span * 0.3, y: p.y - span * 0.5))
                birds.addQuadCurve(to: CGPoint(x: p.x + span, y: p.y - span * 0.65),
                                   control: CGPoint(x: p.x + span * 0.26, y: p.y - span * 0.6))
            }
            context.stroke(birds, with: .color(Color.black.opacity(0.48)), lineWidth: 1.2 * unit)
        }
    }

    private func ridge(_ heights: [CGFloat], top: Color, base: Color, seed: Int, in context: inout GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: horizon + 1))
        let count = (heights.count - 1) * 48
        for i in 0...count {
            let j = min(i / 48, heights.count - 2)
            let t = CGFloat(i - j * 48) / 48
            let level = heights[j] + (heights[j + 1] - heights[j]) * t
            let detail = sin(CGFloat(i) * 0.29 + CGFloat(seed)) * 2.2 + sin(CGFloat(i) * 0.73) + noise(i + seed) * 2
            path.addLine(to: CGPoint(x: w * CGFloat(i) / CGFloat(count), y: h * level / 100 + unit * detail))
        }
        path.addLine(to: CGPoint(x: w, y: horizon + 1))
        context.fill(path, with: gradient([top, base], h * (heights.min() ?? 50) / 100, horizon))
    }

    private func water(in context: inout GraphicsContext) {
        let bounds = CGRect(x: 0, y: horizon, width: w, height: h - horizon)
        context.fill(Path(bounds), with: gradient([color(0xE4E4C9, 0x789697), color(0x77A99E, 0x224552)], horizon, h))
        var ripples = Path()
        var shine = Path()
        for i in 0..<180 {
            let depth = noise(i + 600)
            let x = noise(i + 134) * w
            let y = horizon + depth * bounds.height
            let width = (3 + 38 * noise(i + 98)) * unit
            ripples.addRect(CGRect(x: x, y: y, width: width, height: 0.35 + depth * 0.6))
            let glint = sun.x + (noise(i) - 0.5) * (40 + depth * 150) * unit
            shine.addRect(CGRect(x: glint, y: y, width: width * 0.48, height: 0.9))
        }
        context.fill(ripples, with: .color(.white.opacity(0.2)))
        context.fill(shine, with: .color(color(0xFFF8D2, 0xCAF3F5).opacity(0.58)))
    }

    private func shore(fromLeft: Bool, reach: CGFloat, top: CGFloat, foot: CGFloat, trees: CGFloat,
                       ink: Color, mist: Color, in context: inout GraphicsContext) {
        let base = h * foot
        let width = w * reach
        let count = max(2, Int(width / max(1.7, trees * unit * 0.08)))
        var bank = Path()
        var forest = Path()
        bank.move(to: CGPoint(x: 0, y: base))
        for i in 0...count {
            let t = CGFloat(i) / CGFloat(count)
            let x = width * t
            let fall = pow(1 - t, 1.35) * (1 + 0.09 * sin(t * 18 + trees) + 0.028 * sin(t * 52))
            let y = base - h * (foot - top) * fall
            let height = trees * unit * (0.28 + noise(i + Int(trees)) * 0.9) * (1 - t * t)
            bank.addLine(to: CGPoint(x: x, y: y - height * 0.22))
            forest.move(to: CGPoint(x: x, y: y - height))
            for side: CGFloat in [1, -1] {
                for j in 1...8 {
                    let tier = side > 0 ? j : 9 - j
                    let f = CGFloat(tier) / 8
                    let spread = 0.7 + 0.55 * noise(tier * 7 + i)
                    let dx = height * (0.025 + f * 0.16) * side * spread
                    let outer = CGPoint(x: x + dx, y: y - height * (1 - f) + 1)
                    let inner = CGPoint(x: x + dx * 0.48, y: outer.y - height * 0.056)
                    forest.addLine(to: side > 0 ? outer : inner)
                    forest.addLine(to: side > 0 ? inner : outer)
                }
            }
            forest.closeSubpath()
        }
        bank.closeSubpath()
        var layer = context
        if !fromLeft { layer.translateBy(x: w, y: 0); layer.scaleBy(x: -1, y: 1) }
        let shade = gradient([ink, mist], top * h, base)
        layer.fill(forest, with: shade)
        layer.fill(bank, with: shade)
        layer.translateBy(x: 0, y: base * 1.66)
        layer.scaleBy(x: 1, y: -0.66)
        layer.fill(bank, with: .color(ink.opacity(0.27)))
        layer.fill(forest, with: .color(ink.opacity(0.12)))
    }

    private func noise(_ i: Int) -> CGFloat {
        let value = sin(CGFloat(i) * 12.9898 + 3.7) * 43758.5453
        return value - floor(value)
    }
}
