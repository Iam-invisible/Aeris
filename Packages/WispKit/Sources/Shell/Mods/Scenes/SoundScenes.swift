import BrowserCore
import SwiftUI

/// The store's pictures of sound mods: a tab popping open with the voice's own wave for browser sounds, and a
/// keyboard being typed on for keyboard sounds.
enum SoundScenes {
    /// Tabs open one after another; the line under them swings the way the voice sounds.
    static func tabs(_ voice: ModVoice, _ pen: ScenePen) {
        pen.card(34, 34, 252, 48, r: 14)
        let turn = pen.phase(4.2)
        let count = min(Int(turn / 1.05) + 1, 4)
        let pop = ScenePen.ramp(turn.truncatingRemainder(dividingBy: 1.05), 0, 0.22)
        for i in 0..<count {
            let isNew = i == count - 1
            let tab = pen.at(71 + CGFloat(i) * 59, 58, scale: isNew ? 0.7 + 0.3 * CGFloat(pop) : 1).faded(isNew ? pop : 1)
            tab.box(-26, -14, 52, 28, r: 8, isNew ? ScenePen.ink : ScenePen.gray(0.09))
            tab.dot(-15, 0, 4, isNew ? ScenePen.sheet : ScenePen.gray(0.35))
            tab.box(-6, -2.5, 24, 5, r: 2.5, isNew ? ScenePen.sheet.opacity(0.8) : ScenePen.gray(0.3))
        }
        let fade = exp(-turn.truncatingRemainder(dividingBy: 1.05) * 2.2)
        wave(voice, pen.at(160, 138), strength: 0.3 + 0.7 * fade)
    }

    private static func wave(_ voice: ModVoice, _ pen: ScenePen, strength: Double) {
        if voice == .wood {
            // Marimba bars; the struck one is lit.
            let hit = pen.turn(7, every: 0.52)
            for i in 0..<7 {
                let h = 62 - CGFloat(i) * 5
                let drop: CGFloat = i == hit ? 3 * CGFloat(strength) : 0
                pen.box(-112 + CGFloat(i) * 33, -h / 2 + drop, 25, h, r: 6, ScenePen.gray(i == hit ? 0.9 : 0.2))
            }
            return
        }
        pen.stroke(ScenePen.ink, width: voice == .retro ? 3 : 2.4) { path in
            for step in 0...180 {
                let x = Double(step) / 180
                let y: Double = switch voice {
                case .retro: sin(x * 46 - pen.t * 7) > 0 ? 1 : -1
                case .glass: sin(x * 90) * exp(-x * 3) * (1 + 0.15 * sin(pen.t * 9))
                case .pluck: sin(x * .pi) * cos(pen.t * 24) * 1.1 * sin(x * .pi * 3 + 0.4)
                case .scifi: sin(pow(x, 2) * 70 - pen.t * 9) * sin(x * .pi)
                default: sin(x * 20 - pen.t * 5) * sin(x * .pi)
                }
                let point = CGPoint(x: -116 + 232 * x, y: -y * 30 * strength)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
    }

    private static let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    /// A keyboard being typed on, with the voice's touch: round typewriter keys, bubbles rising, strings behind.
    static func keyboard(_ voice: ModVoice, _ pen: ScenePen) {
        let deck = pen.at(160, 108)
        if voice == .pluck {
            for i in 0..<4 {
                let y = -84 + CGFloat(i) * 9, hit = pen.turn(4, every: 0.32) == i
                let swing = hit ? CGFloat(sin(pen.t * 60)) * 4 : 0
                deck.stroke(ScenePen.gray(hit ? 0.7 : 0.2), width: 1.2) { path in
                    path.move(to: CGPoint(x: -140, y: y))
                    path.addQuadCurve(to: CGPoint(x: 140, y: y), control: CGPoint(x: 0, y: y + swing))
                }
            }
        }
        deck.card(-138, -50, 276, 124, r: 18)
        // Which key is down: a new one each beat, never the same twice in a row.
        let clock = pen.t + 0.1 // a key is all the way down in a still
        let beat = Int(clock / 0.24)
        let down = ScenePen.ramp(clock.truncatingRemainder(dividingBy: 0.24), 0.2, 0.05)
        let target = Int(sceneScatter(beat, 7) * 26)
        let travel: CGFloat = voice == .mechanical ? 4 : 2.4
        var index = 0
        for (row, letters) in rows.enumerated() {
            let inset = -126 + CGFloat(row) * 9
            for (column, letter) in letters.enumerated() {
                let pressed = index == target ? down : 0
                key(voice, deck, x: inset + CGFloat(column) * 25.4, y: -39 + CGFloat(row) * 26, w: 22, String(letter), pressed, travel)
                index += 1
            }
        }
        let space = beat % 6 == 5 ? down : 0
        key(voice, deck, x: -62, y: 39, w: 124, "", space, travel)
        if voice == .bubbles {
            for i in 0..<9 {
                let life = (pen.t * 0.45 + sceneScatter(i, 1)).truncatingRemainder(dividingBy: 1)
                let x = -120 + 240 * sceneScatter(i, 2) + sin(pen.t * 2 + Double(i)) * 5
                deck.faded((1 - life) * 0.8).ring(x, 20 - 130 * life, 4 + 8 * sceneScatter(i, 3), width: 1.6, ScenePen.ink)
            }
        }
    }

    private static func key(_ voice: ModVoice, _ pen: ScenePen, x: CGFloat, y: CGFloat, w: CGFloat, _ letter: String,
                            _ pressed: Double, _ travel: CGFloat) {
        let y = y + travel * CGFloat(pressed)
        let r: CGFloat = voice == .typewriter || voice == .bubbles ? 11 : voice == .wood ? 3 : 6
        if voice == .mechanical || voice == .wood { pen.box(x, y + (travel - travel * CGFloat(pressed)), w, 22, r: r, ScenePen.gray(0.3)) }
        pen.box(x, y, w, 22, r: r, ScenePen.sheet)
        pen.box(x, y, w, 22, r: r, ScenePen.gray(0.08 + 0.87 * pressed))
        if voice == .typewriter { pen.outline(x + 0.7, y + 0.7, w - 1.4, 20.6, r: r, width: 1.4, ScenePen.gray(0.5)) }
        if !letter.isEmpty {
            pen.text(letter, x + w / 2, y + 11, 9.5, weight: .medium, design: voice == .typewriter ? .serif : .rounded,
                     pressed > 0.5 ? ScenePen.sheet : ScenePen.gray(0.65), anchor: .center)
        }
    }
}
