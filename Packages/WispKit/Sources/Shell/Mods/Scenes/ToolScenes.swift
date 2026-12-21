import BrowserCore
import SwiftUI

/// The store's pictures of Wisp's own tools: each one doing its job in a small window.
enum ToolScenes {
    static func draw(_ feature: BrowserFeature, _ pen: ScenePen) {
        switch feature {
        case .reader: reader(pen)
        case .darkMode: dark(pen)
        case .translate: translate(pen)
        case .screenshots: screenshot(pen)
        case .bangs: bangs(pen)
        case .assistant: assistant(pen)
        case .askBar: askBar(pen)
        case .notes: notes(pen)
        case .pageWatch: pageWatch(pen)
        case .webApps: webApps(pen)
        case .sideApps: sideApps(pen)
        case .boosts: boosts(pen)
        case .focus: focus(pen)
        case .quiz: quiz(pen)
        case .explainSimply: explain(pen)
        case .lectureMode: lecture(pen)
        case .studySessions: study(pen)
        case .miniPlayer: player(pen)
        case .vpn: vpn(pen)
        case .media, .passwords, .mods: pen.symbol(feature.systemImage, 160, 100, 64)
        }
    }

    private static let widths: [CGFloat] = [196, 182, 200, 158, 192, 120, 188]

    /// The first letters of `text` while it's being typed; all of it in a still.
    private static func typed(_ text: String, _ pen: ScenePen, from start: Double, perSecond: Double = 12, period: Double = 6) -> String {
        String(text.prefix(max(0, Int((pen.phase(period) - start) * perSecond))))
    }

    private static func reader(_ pen: ScenePen) {
        let page = pen.window()
        let on = CGFloat(pen.on)
        page.line(20, 18, 120 + 40 * on, 0.8, h: 9)
        let ads = page.faded(1 - pen.on)
        ads.box(162, 40, 62, 96, r: 5, ScenePen.gray(0.13))
        ads.box(20, 92, 130, 30, r: 5, ScenePen.gray(0.13))
        ads.text("AD", 193, 88, 12, weight: .bold, ScenePen.gray(0.35), anchor: .center)
        ads.text("AD", 85, 107, 12, weight: .bold, ScenePen.gray(0.35), anchor: .center)
        for i in 0..<6 {
            let pushed: CGFloat = i > 2 ? 40 * (1 - on) : 0
            page.line(20, 42 + CGFloat(i) * (16 + 3 * on) + pushed, 130 + (widths[i] - 130) * on, 0.32)
        }
        let badge = pen.faded(pen.on).at(262, 148, scale: 0.8 + 0.2 * on)
        badge.card(-25, -25, 50, 50, r: 25)
        badge.text("Aa", 0, 0, 20, weight: .medium, design: .serif, anchor: .center)
    }

    private static func dark(_ pen: ScenePen) {
        func page(_ pen: ScenePen, _ back: Color, _ front: Color) {
            pen.card(40, 26, 240, 200, r: 13, back)
            for i in 0..<3 { pen.dot(54 + CGFloat(i) * 9, 37, 2.6, front.opacity(0.25)) }
            pen.box(60, 62, 100, 9, r: 4.5, front.opacity(0.85))
            for i in 0..<5 { pen.box(60, 86 + CGFloat(i) * 18, widths[i], 5, r: 2.5, front.opacity(0.35)) }
        }
        page(pen, .white, .black)
        let edge = 320 * CGFloat(0.5 + 0.5 * sin((pen.t - ScenePen.posterTime) * 0.9))
        page(pen.clipped(edge, 0, 320 - edge, 200), Color(white: 0.11), .white)
        pen.box(edge - 1, 16, 2, 200, r: 1, ScenePen.gray(0.5))
        pen.card(edge - 13, 94, 26, 26, r: 13)
        pen.symbol("circle.lefthalf.filled", edge, 107, 13)
    }

    private static func translate(_ pen: ScenePen) {
        let words = ["Hello", "Bonjour", "Hola", "こんにちは", "Ciao", "안녕하세요"]
        let turn = pen.turn(words.count, every: 1.6), part = ScenePen.ramp(pen.phase(1.6), 0, 0.3)
        pen.card(46, 34, 150, 62, r: 18)
        pen.text("Hello", 121, 65, 24, weight: .semibold, anchor: .center)
        pen.card(124, 108, 150, 62, r: 18, ScenePen.ink)
        let word = pen.faded(part).at(199, 139 + 8 * (1 - CGFloat(part)))
        word.text(words[max(turn, 1)], 0, 0, 22, weight: .semibold, ScenePen.sheet, anchor: .center)
        pen.symbol("translate", 228, 62, 24, ScenePen.gray(0.4))
    }

    private static func screenshot(_ pen: ScenePen) {
        let page = pen.window()
        page.line(20, 18, 110, 0.8, h: 9)
        page.box(20, 40, 92, 62, r: 7, ScenePen.gray(0.14))
        page.symbol("mountain.2.fill", 66, 74, 26, ScenePen.gray(0.3))
        for i in 0..<4 { page.line(124, 44 + CGFloat(i) * 16, 92 - CGFloat(i % 2) * 22) }
        for i in 0..<3 { page.line(20, 116 + CGFloat(i) * 16, widths[i]) }
        let on = CGFloat(pen.on)
        let w = 30 + 92 * on, h = 24 + 56 * on
        pen.outline(54, 78, w, h, r: 3, width: 2, ScenePen.ink, dash: [6, 5], dashPhase: CGFloat(-pen.t * 14))
        pen.symbol("plus", 54 + w, 78 + h, 20, weight: .light)
        let label = pen.at(54 + w / 2, 78 + h + 16).faded(pen.on)
        label.card(-31, -9, 62, 18, r: 6, ScenePen.ink)
        label.text("184 × 160", 0, 0, 9.5, weight: .medium, ScenePen.sheet, anchor: .center)
    }

    private static func searchBar(_ pen: ScenePen, y: CGFloat, _ symbol: String, _ text: String, caret: Bool = true) {
        pen.card(34, y, 252, 44, r: 22)
        pen.symbol(symbol, 58, y + 22, 15, ScenePen.gray(0.5))
        pen.text(text, 76, y + 22, 16, weight: .medium)
        guard caret, pen.phase(1) < 0.6 else { return }
        pen.box(79 + CGFloat(text.count) * 8.2, y + 13, 2, 18, r: 1, ScenePen.ink)
    }

    private static func bangs(_ pen: ScenePen) {
        let options = [("!yt lo-fi beats", "YouTube", "play.rectangle"), ("!w black holes", "Wikipedia", "book"), ("!gh webkit", "GitHub", "chevron.left.forwardslash.chevron.right")]
        let turn = (pen.turn(3, every: 3.5) + 2) % 3
        let option = options[turn]
        let isPoster = pen.t == ScenePen.posterTime
        let text = isPoster ? options[0].0 : typed(option.0, pen, from: 0.2, perSecond: 10, period: 3.5)
        searchBar(pen, y: 44, "magnifyingglass", text, caret: false)
        let shown = isPoster ? options[0] : option
        let row = pen.faded(isPoster ? 1 : ScenePen.ramp(pen.phase(3.5), 0.5, 0.9))
        row.card(34, 100, 252, 52, r: 16)
        row.box(46, 111, 30, 30, r: 8, ScenePen.gray(0.09))
        row.symbol(shown.2, 61, 126, 14)
        row.text("Search \(shown.1)", 88, 126, 14.5, weight: .medium)
        row.symbol("return", 266, 126, 12, ScenePen.gray(0.4))
    }

    private static func assistant(_ pen: ScenePen) {
        let page = pen.window()
        for i in 0..<8 { page.line(20, 18 + CGFloat(i) * 17, widths[i % 7], 0.14) }
        let up = CGFloat(ScenePen.ramp(pen.phase(6), 0.3, 1) - ScenePen.ramp(pen.phase(6), 5.5, 5.95))
        let card = pen.faded(Double(up)).at(0, 14 * (1 - up))
        card.card(92, 84, 198, 92, r: 16)
        card.symbol("sparkles", 112, 104, 15)
        card.text("In short", 126, 104, 13)
        for i in 0..<3 {
            let part = ScenePen.ramp(pen.phase(6), 1 + Double(i) * 0.5, 1.7 + Double(i) * 0.5)
            card.dot(110, 126.5 + CGFloat(i) * 16, 2, ScenePen.gray(0.5 * part))
            card.line(118, 124 + CGFloat(i) * 16, [150, 132, 104][i] * part, 0.5)
        }
    }

    private static func askBar(_ pen: ScenePen) {
        var glow = pen
        glow.context.addFilter(.blur(radius: 16))
        let breath = 0.55 + 0.25 * sin(pen.t * 1.6)
        glow.outline(34, 52, 252, 44, r: 22, width: 12, Color(white: 0.75).opacity(breath))
        let question = "why is the sky blue?"
        searchBar(pen, y: 52, "sparkle.magnifyingglass", pen.t == ScenePen.posterTime ? question : typed(question, pen, from: 0.2, perSecond: 16), caret: false)
        let answer = ScenePen.ramp(pen.phase(6), 1.7, 2.2) - ScenePen.ramp(pen.phase(6), 5.5, 5.95)
        let card = pen.faded(answer)
        card.card(34, 108, 252, 62, r: 16)
        for i in 0..<3 {
            card.line(52, 124 + CGFloat(i) * 13, [210, 196, 120][i] * ScenePen.ramp(pen.phase(6), 2 + Double(i) * 0.35, 2.5 + Double(i) * 0.35), 0.4)
        }
    }

    private static func notes(_ pen: ScenePen) {
        for (i, turn) in [-9.0, 5, -2].enumerated() {
            let note = pen.at(160, 106, degrees: turn + sin(pen.t * 0.9 + Double(i)) * 0.8)
            note.card(-72, -66, 144, 138, r: 12)
            guard i == 2 else { continue }
            note.text("Trip", -54, -42, 16, weight: .bold)
            for j in 0..<4 {
                let done = ScenePen.ramp(pen.phase(6), 0.6 + Double(j) * 0.7, 0.9 + Double(j) * 0.7) - ScenePen.ramp(pen.phase(6), 5.5, 5.9)
                let y = -18 + CGFloat(j) * 21
                note.ring(-48, y, 5.5, width: 1.4, ScenePen.gray(0.35))
                note.faded(done).symbol("checkmark.circle.fill", -48, y, 13)
                note.line(-34, y - 2.5, [78, 60, 84, 48][j], 0.5 - 0.25 * done)
            }
        }
    }

    private static func pageWatch(_ pen: ScenePen) {
        let page = pen.window()
        page.box(20, 18, 84, 98, r: 10, ScenePen.gray(0.1))
        page.symbol("headphones", 62, 67, 42, ScenePen.gray(0.6))
        page.line(120, 24, 92, 0.6, h: 7)
        page.line(120, 40, 70, 0.25)
        let dropped = pen.on
        page.faded(1 - dropped).text("$129", 120, 72, 26, weight: .bold)
        page.faded(dropped).at(0, 10 * (1 - CGFloat(dropped))).text("$89", 120, 72, 26, weight: .bold)
        page.outline(113, 54, 78, 36, r: 8, width: 1.6, ScenePen.gray(0.55), dash: [4, 4], dashPhase: CGFloat(-pen.t * 8))
        page.box(120, 100, 84, 20, r: 10, ScenePen.gray(0.1))
        let alert = pen.faded(dropped).at(0, -12 * (1 - CGFloat(dropped)))
        alert.card(150, 14, 154, 40, r: 12)
        alert.symbol("bell.badge.fill", 170, 34, 15)
        alert.text("Price dropped", 186, 28, 11.5)
        alert.text("$129 → $89", 186, 42, 10, weight: .regular, ScenePen.gray(0.6))
    }

    private static func webApps(_ pen: ScenePen) {
        // A window shrinks into its own icon in the Dock.
        let on = CGFloat(pen.on)
        pen.card(62, 140, 196, 46, r: 14)
        let icons = ["envelope.fill", "calendar", "", "music.note"]
        for (i, icon) in icons.enumerated() where !icon.isEmpty {
            pen.box(72 + CGFloat(i) * 46, 146, 34, 34, r: 9, ScenePen.gray(0.12))
            pen.symbol(icon, 89 + CGFloat(i) * 46, 163, 15, ScenePen.gray(0.55))
        }
        // Where the window was.
        pen.faded(pen.on * 0.5).outline(70, 18, 180, 108, r: 12, width: 1.5, ScenePen.gray(0.5), dash: [5, 6])
        pen.faded(pen.on * 0.5).symbol("arrow.down", 160, 72, 22, weight: .light, ScenePen.gray(0.7))
        let hop = on > 0.98 ? CGFloat(max(0, sin((pen.phase(6) - 1.9) * 6)) * exp(-(pen.phase(6) - 1.9) * 1.6)) * 22 : 0
        let x = 160 + 21 * on, y = 72 + 91 * on - hop, w = 180 + (34 - 180) * on, h = 108 + (34 - 108) * on
        pen.card(x - w / 2, y - h / 2, w, h, r: 12 - 3 * on, on > 0.5 ? ScenePen.ink : ScenePen.sheet)
        if on < 0.5 {
            let inside = pen.faded(Double(1 - on * 2))
            for i in 0..<3 { inside.line(90, 46 + CGFloat(i) * 18, [120, 96, 110][i], 0.28) }
        } else {
            pen.symbol("bubble.left.and.bubble.right.fill", x, y, 14, ScenePen.sheet)
        }
    }

    private static func sideApps(_ pen: ScenePen) {
        let page = pen.window()
        let open = CGFloat(pen.on)
        page.line(18, 18, 84, 0.8, h: 8)
        for i in 0..<7 { page.line(18, 40 + CGFloat(i) * 17, min(widths[i], 188 - 88 * open), 0.22) }
        page.card(212 - 104 * open, -10, 130, 190, r: 0)
        let chat = page.at(212 - 104 * open, 0)
        for i in 0..<4 {
            let mine = i % 2 == 1
            chat.box(mine ? 34 : 10, 16 + CGFloat(i) * 33, 60, 24, r: 10, mine ? ScenePen.ink : ScenePen.gray(0.11))
        }
        page.box(212, -4, 30, 180, r: 0, ScenePen.sheet)
        page.box(212, -4, 0.8, 180, r: 0, ScenePen.gray(0.15))
        for (i, icon) in ["bubble.left.fill", "envelope.fill", "music.note", "calendar"].enumerated() {
            if i == 0 { page.box(215, 11, 22, 22, r: 6, ScenePen.gray(0.12 * Double(open))) }
            page.symbol(icon, 226, 22 + CGFloat(i) * 29, 11, ScenePen.gray(i == 0 ? 0.9 : 0.4))
        }
    }

    private static func boosts(_ pen: ScenePen) {
        let styles: [(Color, Color, Font.Design)] = [
            (ScenePen.sheet, ScenePen.ink, .default),
            (Color(red: 0.96, green: 0.93, blue: 0.86), Color(red: 0.3, green: 0.22, blue: 0.15), .serif),
            (Color(red: 0.12, green: 0.15, blue: 0.2), Color(red: 0.78, green: 0.86, blue: 0.95), .monospaced),
            (Color(red: 0.88, green: 0.93, blue: 0.88), Color(red: 0.16, green: 0.32, blue: 0.24), .rounded),
        ]
        func page(_ pen: ScenePen, _ style: (Color, Color, Font.Design)) {
            pen.card(40, 26, 240, 200, r: 13, style.0)
            pen.text("Your web", 62, 70, 30, weight: .bold, design: style.2, style.1)
            for i in 0..<4 { pen.box(62, 98 + CGFloat(i) * 17, widths[i], 5, r: 2.5, style.1.opacity(0.4)) }
            pen.box(62, 168, 70, 20, r: 10, style.1)
        }
        let turn = pen.turn(4, every: 2.2), part = CGFloat(ScenePen.ramp(pen.phase(2.2), 0, 0.5))
        page(pen, styles[(turn + 3) % 4])
        page(pen.clipped(0, 0, 320 * part, 200), styles[turn])
        pen.card(236, 12, 44, 44, r: 22)
        pen.symbol("paintbrush.fill", 258, 34, 18)
    }

    private static func focus(_ pen: ScenePen) {
        let calm = pen.on
        let rest = pen.faded(1 - calm * 0.85)
        rest.card(14, 30, 70, 150, r: 10)
        rest.card(236, 30, 70, 150, r: 10)
        for i in 0..<5 {
            rest.line(26, 48 + CGFloat(i) * 22, 46, 0.25)
            rest.line(248, 48 + CGFloat(i) * 22, 46, 0.25)
        }
        let grow = CGFloat(calm) * 14
        pen.card(96 - grow, 20 - grow * 0.4, 128 + grow * 2, 200, r: 12)
        pen.ring(160, 88, 36, width: 6, ScenePen.gray(0.1))
        pen.ring(160, 88, 36, 1 - pen.phase(12) / 14, width: 6, ScenePen.ink)
        pen.text("25", 160, 88, 26, design: .rounded, anchor: .center)
        for i in 0..<3 { pen.line(118, 144 + CGFloat(i) * 15, [84, 74, 80][i], 0.24) }
    }

    private static func quiz(_ pen: ScenePen) {
        for i in (1...2).reversed() {
            pen.at(160, 100 + CGFloat(i) * 9, scale: 1 - CGFloat(i) * 0.06).card(-92, -58, 184, 116, r: 16)
        }
        let turn = pen.phase(5), flip = ScenePen.ramp(turn, 1.4, 2) - ScenePen.ramp(turn, 4.3, 4.9)
        let back = flip > 0.5
        let card = pen.at(160, 98, stretch: max(abs(CGFloat(cos(flip * .pi))), 0.02))
        card.card(-92, -58, 184, 116, r: 16, back ? ScenePen.ink : ScenePen.sheet)
        card.text(back ? "ANSWER" : "QUESTION", 0, -36, 9.5, tracking: 1, back ? ScenePen.sheet.opacity(0.6) : ScenePen.gray(0.45), anchor: .center)
        card.text(back ? "Mitochondria" : "The powerhouse", 0, back ? 0 : -8, 19, back ? ScenePen.sheet : ScenePen.ink, anchor: .center)
        if !back { card.text("of the cell?", 0, 15, 19, anchor: .center) }
    }

    private static func explain(_ pen: ScenePen) {
        let page = pen.window()
        for i in 0..<9 { page.line(16, 14 + CGFloat(i) * 11, [206, 200, 208, 196, 204, 190, 206, 150, 190][i], (2...4).contains(i) ? 0.55 : 0.2, h: 5) }
        page.box(12, 33, 214, 31, r: 4, ScenePen.gray(0.1))
        let up = CGFloat(pen.on)
        let bubble = pen.faded(pen.on).at(0, 12 * (1 - up))
        bubble.card(70, 112, 180, 64, r: 18, ScenePen.ink)
        bubble.text("In plain words:", 88, 132, 10.5, weight: .medium, ScenePen.sheet.opacity(0.6))
        bubble.text("plants eat sunlight.", 88, 152, 15.5, ScenePen.sheet)
    }

    private static func lecture(_ pen: ScenePen) {
        pen.card(24, 30, 164, 140, r: 12, Color(white: 0.13))
        pen.text("E = mc²", 106, 82, 25, weight: .medium, design: .serif, .white.opacity(0.9), anchor: .center)
        let progress = CGFloat(0.15 + 0.75 * pen.phase(9) / 9)
        pen.box(36, 150, 140, 3, r: 1.5, .white.opacity(0.25))
        pen.box(36, 150, 140 * progress, 3, r: 1.5, .white)
        pen.dot(36 + 140 * progress, 151.5, 4, .white)
        for i in 0..<3 {
            let shown = pen.t == ScenePen.posterTime ? 1 : ScenePen.ramp(pen.phase(9), 0.6 + Double(i) * 2.4, 1.1 + Double(i) * 2.4) - ScenePen.ramp(pen.phase(9), 8.5, 8.9)
            let note = pen.faded(shown).at(8 * (1 - CGFloat(shown)), CGFloat(i) * 48)
            note.card(200, 30, 100, 40, r: 9)
            note.text(["2:14", "8:40", "15:02"][i], 210, 42, 9.5, weight: .bold, design: .monospaced)
            note.line(210, 52, [76, 62, 70][i], 0.3, h: 4)
            note.line(210, 59, [50, 70, 44][i], 0.2, h: 4)
        }
    }

    private static func study(_ pen: ScenePen) {
        let left = 1500 - Int(pen.t * 40) % 1500
        pen.ring(112, 100, 58, width: 9, ScenePen.gray(0.1))
        pen.ring(112, 100, 58, Double(left) / 1500, width: 9, ScenePen.ink)
        pen.text(String(format: "%d:%02d", left / 60, left % 60), 112, 98, 25, design: .rounded, anchor: .center)
        pen.text("Work", 112, 119, 11, weight: .medium, ScenePen.gray(0.5), anchor: .center)
        for i in 0..<7 {
            let h = [34, 58, 22, 76, 64, 92, 48][i] * (0.9 + 0.1 * sin(pen.t * 1.2 + Double(i)))
            pen.box(200 + CGFloat(i) * 14, 150 - h, 9, h, r: 4.5, ScenePen.gray(i == 5 ? 1 : 0.2))
        }
    }

    private static func player(_ pen: ScenePen) {
        pen.card(46, 46, 228, 108, r: 20)
        // The record keeps turning while the song plays.
        let record = pen.at(100, 92, degrees: pen.t * 60)
        record.dot(0, 0, 34, Color(white: 0.09))
        for r in [28.0, 23, 18] { record.ring(0, 0, r, width: 0.6, Color(white: 0.34)) }
        record.dot(0, 0, 12, Color(red: 0.8, green: 0.52, blue: 0.38))
        record.box(-2, -11, 4, 6, r: 1, .white.opacity(0.7))
        record.dot(0, 0, 2, Color(white: 0.09))
        pen.line(148, 66, 84, 0.8, h: 7)
        pen.line(148, 80, 56, 0.3)
        for (i, icon) in ["backward.fill", "pause.fill", "forward.fill"].enumerated() {
            pen.symbol(icon, 164 + CGFloat(i) * 32, 108, i == 1 ? 18 : 13)
        }
        let part = CGFloat(0.2 + 0.6 * pen.phase(14) / 14)
        pen.box(62, 138, 196, 3.5, r: 2, ScenePen.gray(0.12))
        pen.box(62, 138, 196 * part, 3.5, r: 2, ScenePen.ink)
    }

    private static func vpn(_ pen: ScenePen) {
        // A globe with a route lighting up across it; green because that's what "on" looks like in Wisp.
        let on = pen.on
        let globe = pen.at(160, 104)
        globe.ring(0, 0, 74, width: 1.4, ScenePen.gray(0.22))
        for i in 0..<6 {
            let a = (pen.t * 0.22 + Double(i) / 6 * .pi).truncatingRemainder(dividingBy: .pi)
            let w = CGFloat(abs(cos(a))) * 74
            globe.stroke(ScenePen.gray(0.12), width: 1) { $0.addEllipse(in: CGRect(x: -w, y: -74, width: w * 2, height: 148)) }
        }
        for y in [-37.0, 0, 37] {
            let w = CGFloat((74 * 74 - y * y).squareRoot())
            globe.stroke(ScenePen.gray(0.12), width: 1) { $0.move(to: CGPoint(x: -w, y: y)); $0.addLine(to: CGPoint(x: w, y: y)) }
        }
        let green = Color(red: 0.2, green: 0.68, blue: 0.42)
        var route = Path()
        route.move(to: CGPoint(x: -116, y: 26))
        route.addQuadCurve(to: CGPoint(x: 112, y: -14), control: CGPoint(x: -10, y: -120))
        globe.context.stroke(route.trimmedPath(from: 0, to: max(on, 0.001)), with: .color(green), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        globe.dot(-116, 26, 5, ScenePen.ink)
        globe.faded(on).dot(112, -14, 5, green)
        globe.card(-24, -24, 48, 48, r: 24)
        globe.symbol("shield.fill", 0, 0, 23, on > 0.5 ? green : Color(red: 0.8, green: 0.3, blue: 0.28))
        if on > 0.5 { globe.symbol("checkmark", 0, -1, 10, weight: .bold, .white) }
    }
}
