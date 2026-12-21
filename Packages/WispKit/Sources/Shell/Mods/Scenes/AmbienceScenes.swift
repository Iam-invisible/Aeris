import BrowserCore
import SwiftUI

/// The store's pictures of ambience loops: the place each one sounds like, filling whatever space it's given. Muted,
/// dark scenery, so white text can sit on it in the spotlight.
enum AmbienceScenes {
    /// `isBanner`: words go on the left, so what matters stands to the right.
    static func draw(_ kind: ModAmbience, _ context: GraphicsContext, _ size: CGSize, _ t: Double, isBanner: Bool) {
        // Details are sized for a 200 pt tall picture and grow with it.
        let s = max(size.height / 200, 0.5)
        switch kind {
        case .rain: rain(context, size, t, s)
        case .brownNoise: brownNoise(context, size, t, s)
        case .waves: waves(context, size, t, s)
        case .fireplace: fireplace(context, size, t, s, at: isBanner ? 0.74 : 0.5)
        case .wind: wind(context, size, t, s)
        case .crickets: crickets(context, size, t, s)
        case .stream: stream(context, size, t, s)
        }
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

    private static func sky(_ context: GraphicsContext, _ size: CGSize, _ colors: [Color]) {
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    /// Everything below a line of hills or water: `y` gives the line's height at each x (0–1).
    private static func ridge(_ context: GraphicsContext, _ size: CGSize, _ color: Color, _ y: (Double) -> Double) {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for step in 0...80 {
            let x = Double(step) / 80
            path.addLine(to: CGPoint(x: x * size.width, y: y(x) * size.height))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    private static func glow(_ context: GraphicsContext, _ center: CGPoint, _ radius: CGFloat, _ color: Color) {
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                     with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: center, startRadius: 0, endRadius: radius))
    }

    private static func rain(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.13, 0.16, 0.21), rgb(0.26, 0.31, 0.37)])
        ridge(context, size, rgb(0.2, 0.25, 0.3)) { 0.62 + 0.05 * sin($0 * 7 + 1) + 0.02 * sin($0 * 19) }
        ridge(context, size, rgb(0.14, 0.18, 0.22)) { 0.74 + 0.04 * sin($0 * 9 + 4) }
        ridge(context, size, rgb(0.17, 0.21, 0.26)) { _ in 0.86 }
        // Rings where drops land on the water.
        for i in 0..<10 {
            let beat = t * 0.9 + sceneScatter(i, 5)
            let life = beat.truncatingRemainder(dividingBy: 1)
            let x = sceneScatter(i &+ Int(beat) &* 31, 6) * size.width, y = size.height * (0.89 + 0.09 * sceneScatter(i, 7))
            let r = 4 * s + 18 * s * life
            context.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.22, width: r * 2, height: r * 0.44)),
                           with: .color(.white.opacity(0.35 * (1 - life))), lineWidth: 1)
        }
        for i in 0..<Int(size.width / 5) {
            let near = sceneScatter(i, 1)
            let fall = (sceneScatter(i, 2) + t * (0.9 + near * 0.8)).truncatingRemainder(dividingBy: 1)
            let length = (10 + 16 * near) * s
            let y = fall * (size.height + length) - length
            let x = sceneScatter(i, 3) * (size.width + 30) - y * 0.08
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - length * 0.08, y: y + length))
            context.stroke(drop, with: .color(.white.opacity(0.1 + 0.25 * near)), style: StrokeStyle(lineWidth: 0.7 + near * 0.8, lineCap: .round))
        }
    }

    private static func waves(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.19, 0.25, 0.34), rgb(0.42, 0.47, 0.53), rgb(0.72, 0.64, 0.56)])
        let sun = CGPoint(x: size.width * 0.72, y: size.height * 0.46)
        glow(context, sun, 90 * s, rgb(0.98, 0.86, 0.68).opacity(0.5))
        context.fill(Path(ellipseIn: CGRect(x: sun.x - 19 * s, y: sun.y - 19 * s, width: 38 * s, height: 38 * s)), with: .color(rgb(0.97, 0.88, 0.74)))
        let layers = [rgb(0.36, 0.47, 0.55), rgb(0.28, 0.4, 0.49), rgb(0.21, 0.33, 0.42), rgb(0.15, 0.26, 0.34), rgb(0.1, 0.19, 0.26)]
        let span = Double(size.width / size.height)
        for (i, color) in layers.enumerated() {
            let depth = Double(i)
            ridge(context, size, color) { x in
                0.52 + depth * 0.1 + (0.012 + depth * 0.005) * sin(x * span * (7 - depth) + t * (0.6 + depth * 0.16) + depth * 2)
                    + 0.012 * sin(t * 0.5 + depth)
            }
        }
    }

    private static func fireplace(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat, at place: CGFloat) {
        sky(context, size, [rgb(0.08, 0.06, 0.06), rgb(0.15, 0.09, 0.07)])
        let x = size.width * place, base = size.height * 0.84
        let flicker = 1 + 0.06 * sin(t * 7) + 0.04 * sin(t * 13.3)
        glow(context, CGPoint(x: x, y: base - 20 * s), 190 * s * flicker, rgb(0.95, 0.42, 0.14).opacity(0.42))
        let colors = [rgb(0.82, 0.28, 0.1), rgb(0.95, 0.52, 0.16), rgb(1, 0.83, 0.45)]
        for (layer, color) in colors.enumerated() {
            var soft = context
            soft.addFilter(.blur(radius: (4 - CGFloat(layer)) * s))
            let count = 7 - layer * 2
            for i in 0..<count {
                let place = Double(i) - Double(count - 1) / 2
                let lick = sin(t * (3.2 + Double(i) * 0.5) + Double(i * 2 + layer)) * 0.5 + sin(t * 6.1 + Double(i)) * 0.25
                let height = (104 - 26 * Double(layer) - abs(place) * 19 + lick * 20) * s
                let half = (19 - Double(layer) * 3) * s, cx = x + place * 21 * s, tip = cx + (lick * 12 - place * 4) * s
                var flame = Path()
                flame.move(to: CGPoint(x: cx - half, y: base))
                flame.addCurve(to: CGPoint(x: tip, y: base - height), control1: CGPoint(x: cx - half * 1.5, y: base - height * 0.45),
                               control2: CGPoint(x: tip - 3 * s, y: base - height * 0.7))
                flame.addCurve(to: CGPoint(x: cx + half, y: base), control1: CGPoint(x: tip + 4 * s, y: base - height * 0.65),
                               control2: CGPoint(x: cx + half * 1.5, y: base - height * 0.4))
                flame.closeSubpath()
                soft.fill(flame, with: .color(color.opacity(0.85)))
            }
        }
        for (i, angle) in [-9.0, 8].enumerated() {
            var log = context
            log.translateBy(x: x + (i == 0 ? -10 : 12) * s, y: base + (i == 0 ? 8 : 2) * s)
            log.rotate(by: .degrees(angle))
            let body = CGRect(x: -74 * s, y: -9 * s, width: 148 * s, height: 19 * s)
            log.fill(Path(roundedRect: body, cornerRadius: 9 * s), with: .color(i == 0 ? rgb(0.25, 0.14, 0.09) : rgb(0.2, 0.11, 0.07)))
            log.fill(Path(ellipseIn: CGRect(x: body.maxX - 12 * s, y: -8 * s, width: 11 * s, height: 17 * s)), with: .color(rgb(0.46, 0.28, 0.17)))
        }
        for i in 0..<16 {
            let life = (t * (0.22 + 0.2 * sceneScatter(i, 1)) + sceneScatter(i, 2)).truncatingRemainder(dividingBy: 1)
            let ex = x + (sceneScatter(i, 3) - 0.5) * 130 * s + sin(t * 2 + Double(i)) * 8 * s * life
            let r = (1 + sceneScatter(i, 4)) * s
            context.fill(Path(ellipseIn: CGRect(x: ex, y: base - 30 * s - life * 150 * s, width: r * 2, height: r * 2)),
                         with: .color(rgb(1, 0.72, 0.36).opacity(0.9 * (1 - life))))
        }
    }

    private static func wind(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.25, 0.31, 0.35), rgb(0.5, 0.55, 0.54)])
        ridge(context, size, rgb(0.34, 0.41, 0.4)) { 0.72 + 0.07 * sin($0 * 5 + 2) }
        // Wisp's own wind lines, blowing.
        for i in 0..<9 {
            let y = size.height * (0.1 + 0.62 * Double(i) / 8), sway = sin(t * 0.8 + Double(i)) * 8 * s
            var gust = Path()
            gust.move(to: CGPoint(x: -20, y: y + 10 * s))
            gust.addCurve(to: CGPoint(x: size.width + 20, y: y - 8 * s), control1: CGPoint(x: size.width * 0.35, y: y - 26 * s + sway),
                          control2: CGPoint(x: size.width * 0.62, y: y + 24 * s - sway))
            let dash = (120 + 80 * sceneScatter(i, 1)) * s
            context.stroke(gust, with: .color(.white.opacity(0.16 + 0.3 * sceneScatter(i, 2))),
                           style: StrokeStyle(lineWidth: 1.5 * s, lineCap: .round, dash: [dash, dash * 1.3], dashPhase: -t * (70 + 50 * sceneScatter(i, 3)) * s))
        }
        let gust = 0.6 + 0.4 * sin(t * 0.9)
        grass(context, size, s, color: rgb(0.17, 0.23, 0.21), count: Int(size.width / 5), height: 0.3) { 26 * gust + sin(t * 4 + $0 * 14) * 7 }
        for i in 0..<7 {
            let life = (t * (0.1 + 0.08 * sceneScatter(i, 5)) + sceneScatter(i, 6)).truncatingRemainder(dividingBy: 1)
            var leaf = context
            leaf.translateBy(x: life * (size.width + 60) - 30, y: size.height * (0.2 + 0.5 * sceneScatter(i, 7)) + sin(t * 2.4 + Double(i)) * 12 * s)
            leaf.rotate(by: .radians(t * 2 + Double(i)))
            leaf.fill(Path(ellipseIn: CGRect(x: -5 * s, y: -2.2 * s, width: 10 * s, height: 4.4 * s)), with: .color(rgb(0.86, 0.72, 0.48)))
        }
    }

    /// Blades along the bottom, leaning by `lean(x)` points (x is 0–1).
    private static func grass(_ context: GraphicsContext, _ size: CGSize, _ s: CGFloat, color: Color, count: Int, height: Double,
                              lean: (Double) -> Double) {
        var blades = Path()
        for i in 0..<count {
            let x = (Double(i) + sceneScatter(i, 11)) / Double(count)
            let h = size.height * height * (0.45 + 0.55 * sceneScatter(i, 12))
            let foot = CGPoint(x: x * size.width, y: size.height + 2)
            let tip = CGPoint(x: foot.x + (lean(x) + (sceneScatter(i, 13) - 0.5) * 10) * s, y: foot.y - h)
            blades.move(to: CGPoint(x: foot.x - 2.4 * s, y: foot.y))
            blades.addQuadCurve(to: tip, control: CGPoint(x: foot.x - s, y: foot.y - h * 0.6))
            blades.addQuadCurve(to: CGPoint(x: foot.x + 2.4 * s, y: foot.y), control: CGPoint(x: foot.x + 2 * s, y: foot.y - h * 0.5))
        }
        context.fill(blades, with: .color(color))
    }

    private static func crickets(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.05, 0.07, 0.13), rgb(0.13, 0.18, 0.26)])
        for i in 0..<Int(size.width / 8) {
            let shine = 0.35 + 0.3 * sin(t * (0.8 + sceneScatter(i, 1)) + Double(i))
            let r = (0.5 + 0.9 * sceneScatter(i, 2)) * s
            context.fill(Path(ellipseIn: CGRect(x: sceneScatter(i, 3) * size.width, y: pow(sceneScatter(i, 4), 1.4) * size.height * 0.7, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(max(shine, 0.08))))
        }
        let moon = CGPoint(x: size.width * 0.78, y: size.height * 0.27)
        glow(context, moon, 66 * s, .white.opacity(0.12))
        let disc = Path(ellipseIn: CGRect(x: moon.x - 17 * s, y: moon.y - 17 * s, width: 34 * s, height: 34 * s))
        context.fill(disc.subtracting(disc.offsetBy(dx: -10 * s, dy: -5 * s)), with: .color(rgb(0.95, 0.93, 0.85)))
        ridge(context, size, rgb(0.08, 0.12, 0.15)) { 0.74 + 0.05 * sin($0 * 6 + 1) }
        grass(context, size, s, color: rgb(0.06, 0.1, 0.1), count: Int(size.width / 4), height: 0.34) { sin(t * 1.1 + $0 * 9) * 5 }
        for i in 0..<9 {
            let pulse = max(0, sin(t * (1.1 + sceneScatter(i, 5) * 0.7) + Double(i) * 1.7))
            let fly = CGPoint(x: (sceneScatter(i, 6) + 0.02 * sin(t * 0.5 + Double(i))) * size.width,
                              y: size.height * (0.52 + 0.36 * sceneScatter(i, 7)) + sin(t * 0.9 + Double(i)) * 6 * s)
            glow(context, fly, 11 * s, rgb(0.96, 0.9, 0.5).opacity(0.75 * pulse))
            context.fill(Path(ellipseIn: CGRect(x: fly.x - 1.4 * s, y: fly.y - 1.4 * s, width: 2.8 * s, height: 2.8 * s)), with: .color(rgb(1, 0.97, 0.75).opacity(pulse)))
        }
    }

    private static func stream(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.17, 0.31, 0.34), rgb(0.12, 0.23, 0.27)])
        // Water bends around three stones.
        let stones = [(0.2, 0.68, 34.0), (0.55, 0.36, 27.0), (0.82, 0.7, 40.0)].map {
            (center: CGPoint(x: $0.0 * size.width, y: $0.1 * size.height), radius: $0.2 * s)
        }
        for i in 0..<17 {
            let row = size.height * (Double(i) + 0.5) / 17
            var flow = Path()
            for step in 0...70 {
                let x = size.width * Double(step) / 70
                var y = row + sin(x / (46 * s) + t * 0.7 + Double(i) * 0.6) * 3.5 * s
                for stone in stones {
                    let dx = (x - stone.center.x) / (stone.radius * 1.5), dy = y - stone.center.y
                    y += (dy >= 0 ? 1 : -1) * stone.radius * 1.05 * exp(-dx * dx) * exp(-abs(dy) / (stone.radius * 1.1))
                }
                step == 0 ? flow.move(to: CGPoint(x: x, y: y)) : flow.addLine(to: CGPoint(x: x, y: y))
            }
            let dash = (50 + 90 * sceneScatter(i, 1)) * s
            context.stroke(flow, with: .color(rgb(0.72, 0.88, 0.88).opacity(0.14 + 0.3 * sceneScatter(i, 2))),
                           style: StrokeStyle(lineWidth: (1.2 + sceneScatter(i, 4)) * s, lineCap: .round, dash: [dash, dash * 0.6], dashPhase: -t * (46 + 34 * sceneScatter(i, 3)) * s))
        }
        for (i, stone) in stones.enumerated() {
            let body = CGRect(x: stone.center.x - stone.radius, y: stone.center.y - stone.radius * 0.72, width: stone.radius * 2, height: stone.radius * 1.44)
            context.fill(Path(ellipseIn: body.offsetBy(dx: 2 * s, dy: 5 * s)), with: .color(.black.opacity(0.22)))
            context.fill(Path(ellipseIn: body), with: .linearGradient(
                Gradient(colors: [rgb(0.56, 0.58, 0.56), rgb(0.33, 0.36, 0.36)]), startPoint: CGPoint(x: body.minX, y: body.minY), endPoint: CGPoint(x: body.midX, y: body.maxY)))
            if i == 2 { context.fill(Path(ellipseIn: CGRect(x: body.minX + 14 * s, y: body.minY + 6 * s, width: 24 * s, height: 10 * s)), with: .color(rgb(0.4, 0.5, 0.36).opacity(0.8))) }
        }
    }

    private static func brownNoise(_ context: GraphicsContext, _ size: CGSize, _ t: Double, _ s: CGFloat) {
        sky(context, size, [rgb(0.14, 0.11, 0.1), rgb(0.2, 0.15, 0.12)])
        let span = Double(size.width / size.height)
        for i in 0..<7 {
            let depth = Double(i)
            ridge(context, size, rgb(0.5 - depth * 0.055, 0.37 - depth * 0.044, 0.28 - depth * 0.034)) { x in
                let x = x * span
                return 0.26 + depth * 0.115 + 0.05 * sin(x * 2.1 + t * 0.35 + depth * 1.7) + 0.026 * sin(x * 5.3 - t * 0.5 + depth * 3)
                    + 0.01 * sin(x * 17 + t * 1.6 + depth)
            }
        }
    }
}
