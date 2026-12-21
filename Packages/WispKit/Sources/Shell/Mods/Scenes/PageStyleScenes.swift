import SwiftUI

/// The store's pictures of page styles: a small page with the style going on and off.
enum PageStyleScenes {
    static func draw(_ id: String, _ pen: ScenePen) {
        switch id {
        case "style.highlighter": highlighter(pen)
        case "style.still": still(pen)
        case "style.focusRings": focusRings(pen)
        case "style.youtubeCalmThumbnails": calmThumbnails(pen)
        case "style.wikipediaBook": book(pen)
        case "style.hackerNewsComfort": comfortable(pen)
        case "style.underlineLinks": underlines(pen)
        case "style.easyReading": spacing(pen)
        case "style.codeFont": code(pen)
        case "style.githubWide": wide(pen)
        case "style.youtubeNoComments": noComments(pen)
        case "style.youtubeNoEndCards": noEndCards(pen)
        case "style.xNoCounts": noCounts(pen)
        default: snippet(pen)
        }
    }

    private static let widths: [CGFloat] = [196, 182, 200, 158, 192, 120, 188, 170]

    private static func highlighter(_ pen: ScenePen) {
        let page = pen.window()
        page.line(20, 18, 96, 0.8, h: 9)
        let yellow = Color(red: 1, green: 0.83, blue: 0)
        for i in 0..<6 {
            let y = 46 + CGFloat(i) * 19
            let part = min(max(pen.on * 3 - Double(i - 1), 0), 1)
            if (1...3).contains(i) { page.box(16, y - 5.5, (widths[i] + 8) * part, 16, r: 3, yellow.opacity(0.6)) }
            page.line(20, y, widths[i], (1...3).contains(i) ? 0.28 + 0.4 * part : 0.22)
        }
    }

    private static func still(_ pen: ScenePen) {
        let page = pen.window()
        // Banners slide about until the style settles them.
        let wild = 1 - pen.on
        page.box(20, 16, 200, 44, r: 8, ScenePen.gray(0.07))
        for i in 0..<3 {
            let drift = CGFloat(sin(pen.t * 5 + Double(i) * 2) * 12 * wild)
            page.box(32 + CGFloat(i) * 62, 26 + drift * 0.5, 50, 24, r: 6, ScenePen.gray(0.16 + 0.1 * Double(i)))
        }
        for i in 0..<3 { page.line(20, 78 + CGFloat(i) * 18, widths[i]) }
        let badge = pen.at(160, 122, scale: 0.8 + 0.2 * pen.on).faded(pen.on)
        badge.card(-24, -24, 48, 48, r: 24)
        badge.box(-8, -9, 5.5, 18, r: 2, ScenePen.ink)
        badge.box(2.5, -9, 5.5, 18, r: 2, ScenePen.ink)
    }

    private static func focusRings(_ pen: ScenePen) {
        let page = pen.window()
        page.line(20, 18, 110, 0.8, h: 9)
        page.line(20, 40, 180)
        let frames = [CGRect(x: 20, y: 62, width: 92, height: 28), CGRect(x: 126, y: 62, width: 92, height: 28),
                      CGRect(x: 20, y: 108, width: 198, height: 30)]
        for frame in frames { page.box(frame.minX, frame.minY, frame.width, frame.height, r: 8, ScenePen.gray(0.09)) }
        page.line(44, 73.5, 44, 0.45)
        page.line(150, 73.5, 44, 0.45)
        page.line(34, 120.5, 70, 0.3)
        // The ring tabs from one to the next.
        let turn = pen.turn(3, every: 1.4), part = ScenePen.ramp(pen.phase(1.4), 0, 0.3)
        let from = frames[(turn + 2) % 3], to = frames[turn]
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * part }
        page.outline(mix(from.minX, to.minX) - 4, mix(from.minY, to.minY) - 4, mix(from.width, to.width) + 8,
                     mix(from.height, to.height) + 8, r: 11, width: 3, ScenePen.ink)
    }

    private static let covers: [(Color, Color)] = [
        (Color(red: 0.86, green: 0.5, blue: 0.36), Color(red: 0.97, green: 0.8, blue: 0.5)),
        (Color(red: 0.3, green: 0.52, blue: 0.66), Color(red: 0.7, green: 0.85, blue: 0.88)),
        (Color(red: 0.42, green: 0.58, blue: 0.42), Color(red: 0.85, green: 0.86, blue: 0.6)),
        (Color(red: 0.55, green: 0.42, blue: 0.62), Color(red: 0.9, green: 0.72, blue: 0.76)),
        (Color(red: 0.75, green: 0.4, blue: 0.42), Color(red: 0.95, green: 0.75, blue: 0.62)),
        (Color(red: 0.28, green: 0.42, blue: 0.58), Color(red: 0.92, green: 0.76, blue: 0.56)),
    ]

    /// A video's thumbnail: hills under a sun, gray unless `color` is 1.
    private static func thumbnail(_ page: ScenePen, _ index: Int, _ frame: CGRect, color: Double) {
        let clip = page.clipped(frame.minX, frame.minY, frame.width, frame.height, r: 6)
        func paint(_ pen: ScenePen, _ sky: Color, _ hill: Color, _ sun: Color) {
            pen.box(frame.minX, frame.minY, frame.width, frame.height, r: 0, sky)
            pen.dot(frame.minX + frame.width * (0.3 + 0.1 * CGFloat(index % 4)), frame.minY + frame.height * 0.42, frame.height * 0.16, sun)
            pen.dot(frame.minX + frame.width * 0.2, frame.maxY + frame.height * 0.55, frame.height * 0.9, hill)
            pen.dot(frame.minX + frame.width * 0.85, frame.maxY + frame.height * 0.75, frame.height * 1.05, hill.opacity(0.85))
        }
        paint(clip, Color(white: 0.78), Color(white: 0.5), Color(white: 0.92))
        if color > 0 { paint(clip.faded(color), covers[index % 6].1, covers[index % 6].0, .white) }
    }

    private static func calmThumbnails(_ pen: ScenePen) {
        let page = pen.window()
        let order = [1, 3, 5, 0, 4, 2]
        let turn = pen.turn(6, every: 1.4), part = ScenePen.ramp(pen.phase(1.4), 0, 0.4)
        func frame(_ i: Int) -> CGRect { CGRect(x: 16 + CGFloat(i % 3) * 71, y: 16 + CGFloat(i / 3) * 66, width: 64, height: 38) }
        for i in 0..<6 {
            let color = i == order[turn] ? part : i == order[(turn + 5) % 6] ? 1 - part : 0
            thumbnail(page, i, frame(i), color: color)
            page.line(frame(i).minX, frame(i).maxY + 6, 52, 0.3, h: 4)
            page.line(frame(i).minX, frame(i).maxY + 13, 34, 0.15, h: 4)
        }
        let a = frame(order[(turn + 5) % 6]), b = frame(order[turn])
        page.pointer(a.midX + (b.midX - a.midX) * part + 4, a.midY + (b.midY - a.midY) * part)
    }

    private static func book(_ pen: ScenePen) {
        let page = pen.window()
        let roomy = CGFloat(pen.on)
        page.faded(1 - pen.on).text("The wind", 24, 26, 24, weight: .semibold)
        page.faded(pen.on).text("The wind", 24, 26, 26, weight: .regular, design: .serif)
        page.box(24, 44, 192, 0.8, r: 0, ScenePen.gray(0.25))
        for i in 0..<7 {
            page.line(24, 56 + CGFloat(i) * (13 + 6 * roomy), min(widths[i], 198 - 18 * roomy), 0.28, h: 5)
        }
    }

    private static func comfortable(_ pen: ScenePen) {
        let page = pen.window()
        let grow = CGFloat(pen.on)
        page.box(0, 0, 240, 13, r: 0, Color(red: 0.9, green: 0.48, blue: 0.22).opacity(0.75))
        for i in 0..<8 {
            let y = 22 + CGFloat(i) * (14 + 12 * grow)
            let inset = 8 + 14 * grow
            page.dot(inset + 2, y + 3, 1.6 + 0.8 * grow, ScenePen.gray(0.3))
            page.line(inset + 10, y, widths[i] * (0.62 + 0.24 * grow), 0.55, h: 3.5 + 3 * grow)
            page.line(inset + 10, y + 6 + 5 * grow, widths[i] * 0.4, 0.18, h: 2.5 + grow)
        }
    }

    private static func underlines(_ pen: ScenePen) {
        let page = pen.window()
        page.line(20, 18, 96, 0.8, h: 9)
        for i in 0..<5 {
            let y = 46 + CGFloat(i) * 21
            page.line(20, y, widths[i], 0.2)
            let x = [70, 120, 34, 88, 110][i], w: CGFloat = [52, 46, 60, 50, 40][i]
            page.box(CGFloat(x) - 3, y - 2, w + 6, 9, r: 0, ScenePen.sheet)
            page.line(CGFloat(x), y, w, 0.6)
            let part = min(max(pen.on * 2 - Double(i) * 0.25, 0), 1)
            page.box(CGFloat(x), y + 8, w * part, 1.8, r: 1, ScenePen.ink)
        }
    }

    private static func spacing(_ pen: ScenePen) {
        let page = pen.window()
        let on = CGFloat(pen.on)
        for (i, words) in ["Room between", "letters, words", "and lines"].enumerated() {
            page.text(words, 120, 34 + CGFloat(i) * (27 + 14 * on), 19, weight: .medium, tracking: 2.6 * on, anchor: .center)
        }
    }

    private static func code(_ pen: ScenePen) {
        let page = pen.window()
        page.box(14, 14, 212, 160, r: 9, ScenePen.gray(0.06))
        let lines = ["func breeze(_ t: Double) {", "    let gust = sin(t * 2)", "    for leaf in leaves {", "        leaf.x += gust", "    }", "}"]
        let typed = Int(pen.phase(7) / 4.5 * 120)
        var left = pen.t == ScenePen.posterTime ? 999 : typed
        for (i, line) in lines.enumerated() where left > 0 {
            let shown = String(line.prefix(left))
            page.text("\(i + 1)", 26, 30 + CGFloat(i) * 20, 10, weight: .regular, design: .monospaced, ScenePen.gray(0.3), anchor: .center)
            page.text(shown, 38, 30 + CGFloat(i) * 20, 11.5, weight: .medium, design: .monospaced, ScenePen.gray(0.85))
            left -= line.count
        }
    }

    private static func wide(_ pen: ScenePen) {
        let page = pen.window()
        let w = 112 + 108 * CGFloat(pen.on), x = (240 - w) / 2
        page.box(x, 14, w, 24, r: 6, ScenePen.gray(0.1))
        page.dot(x + 13, 26, 5, ScenePen.gray(0.35))
        page.line(x + 24, 23.5, w * 0.3, 0.45)
        page.outline(x, 46, w, 130, r: 6, width: 1, ScenePen.gray(0.16))
        for i in 0..<5 {
            let y = 57 + CGFloat(i) * 19
            page.box(x + 9, y - 2, 9, 9, r: 2, ScenePen.gray(0.2))
            page.line(x + 24, y, w * [0.3, 0.22, 0.36, 0.26, 0.3][i], 0.4)
            page.line(x + w * 0.62, y, w * 0.28, 0.15)
        }
        for side in [-1.0, 1.0] {
            let pen = page.faded(0.5 + 0.5 * sin(pen.t * 3)).at(120 + CGFloat(side) * (w / 2 - 1), 108)
            pen.box(-2, -15, 4, 30, r: 2, ScenePen.ink)
        }
    }

    private static func noComments(_ pen: ScenePen) {
        let page = pen.window()
        thumbnail(page, 1, CGRect(x: 16, y: 12, width: 208, height: 84), color: 1)
        play(page, 120, 54)
        page.line(16, 104, 130, 0.6, h: 6)
        for i in 0..<3 {
            let gone = min(max(pen.on * 2 - Double(2 - i) * 0.4, 0), 1)
            let row = page.faded(1 - gone).at(CGFloat(gone) * 14, 0)
            let y = 122 + CGFloat(i) * 18
            row.dot(23, y + 4, 6, ScenePen.gray(0.22))
            row.line(36, y, 150 - CGFloat(i) * 24, 0.25)
            row.line(36, y + 7, 90, 0.14, h: 4)
        }
    }

    private static func noEndCards(_ pen: ScenePen) {
        let page = pen.window()
        thumbnail(page, 5, CGRect(x: 14, y: 12, width: 212, height: 122), color: 1)
        let frames = [CGRect(x: 30, y: 28, width: 68, height: 40), CGRect(x: 142, y: 28, width: 68, height: 40),
                      CGRect(x: 86, y: 78, width: 68, height: 40)]
        for (i, frame) in frames.enumerated() {
            let gone = min(max(pen.on * 2 - Double(i) * 0.35, 0), 1)
            guard gone < 1 else { continue }
            let card = page.faded(1 - gone).at(frame.midX, frame.midY, scale: 1 - 0.3 * gone)
            card.card(-34, -20, 68, 40, r: 5, Color(white: 0.2))
            card.line(-26, 8, 36, 0)
            card.box(-26, 8, 36, 4, r: 2, .white.opacity(0.7))
        }
        page.box(14, 141, 212, 3, r: 1.5, ScenePen.gray(0.12))
        page.box(14, 141, 196, 3, r: 1.5, ScenePen.gray(0.6))
    }

    private static func noCounts(_ pen: ScenePen) {
        let page = pen.window()
        for i in 0..<2 {
            let y = CGFloat(i) * 76
            page.dot(30, y + 28, 11, ScenePen.gray(0.25))
            page.line(50, y + 18, 70, 0.6, h: 6)
            page.line(50, y + 32, 160, 0.25)
            page.line(50, y + 43, 122, 0.25)
            for (j, icon) in ["bubble.left", "arrow.2.squarepath", "heart", "chart.bar"].enumerated() {
                let x = 55 + CGFloat(j) * 44
                page.symbol(icon, x, y + 62, 9, ScenePen.gray(0.5))
                let count = ["48", "1.2K", "9K", "310K"][j]
                page.faded(1 - pen.on).text(count, x + 9, y + 62, 8.5, weight: .medium, ScenePen.gray(0.55))
            }
            page.box(0, y + 76, 240, 0.8, r: 0, ScenePen.gray(0.12))
        }
    }

    /// A Spicetify snippet: a bit of CSS.
    private static func snippet(_ pen: ScenePen) {
        let page = pen.window()
        page.text("{ }", 120, 66, 54, weight: .light, design: .monospaced, ScenePen.gray(0.75), anchor: .center)
    }

    static func play(_ page: ScenePen, _ x: CGFloat, _ y: CGFloat) {
        page.dot(x, y, 14, .black.opacity(0.55))
        page.symbol("play.fill", x + 1, y, 11, .white)
    }
}
