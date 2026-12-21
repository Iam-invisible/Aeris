import SwiftUI

/// Text the assistant writes, arriving like a breath of wind: a soft front sweeps across it from the left, and
/// each letter drifts in, slightly blurred and swaying, then settles. No wind lines, just their feel.
///
/// Why: the assistant's words (answers, summaries, tab names) shouldn't just pop in. This makes them feel carried
/// in, in the brand's language, without slowing anything down: a growing answer reveals only its new words, and
/// the reveal catches up with fast text instead of holding it back.
///
/// Respects the motion setting: Calm is slower and Snappy quicker, Reduce Motion keeps only a plain fade, and
/// motion off shows the text at once. Style it like `Text` (font, color and line limit apply).
public struct BreezeText: View {
    private let content: Text
    /// The plain characters, to tell new text from text that kept growing.
    private let plain: String
    private let animatesOnAppear: Bool
    private let animatesChanges: Bool
    private let delay: Double

    /// Where the reveal front was (in characters) when the current sweep started, and when that was.
    @State private var from: Double = 0
    @State private var started: Date?
    @State private var hasAppeared = false
    @State private var settledToken = 0
    @Environment(\.wispMotion) private var motion

    /// Characters over which a letter goes from hidden to settled.
    static let edge: Double = 16

    /// - Parameters:
    ///   - animatesOnAppear: sweep in when the view first appears (a sheet's results). Otherwise only changes
    ///     sweep in, so text that's already there doesn't replay when a list scrolls or a panel reopens.
    ///   - animatesChanges: whether a change sweeps in. A tab title passes true only while the assistant (or you)
    ///     named the tab, so ordinary page titles just change.
    ///   - delay: seconds to wait before the sweep starts, to stagger several pieces of text.
    public init(_ text: String, animatesOnAppear: Bool = false, animatesChanges: Bool = true, delay: Double = 0) {
        content = Text(text)
        plain = text
        self.animatesOnAppear = animatesOnAppear
        self.animatesChanges = animatesChanges
        self.delay = delay
    }

    public init(_ text: AttributedString, animatesOnAppear: Bool = false, animatesChanges: Bool = true,
                delay: Double = 0) {
        content = Text(text)
        plain = String(text.characters)
        self.animatesOnAppear = animatesOnAppear
        self.animatesChanges = animatesChanges
        self.delay = delay
    }

    public var body: some View {
        Group {
            if let started, motion.animation != nil, !isSettled(at: .now) {
                TimelineView(.animation) { context in
                    content.textRenderer(BreezeRenderer(front: front(at: context.date, started: started),
                                                        edge: Self.edge,
                                                        drifts: motion.allowsAmbientMotion))
                }
                .task(id: settledToken) {
                    // Redraw once the sweep is done, so the timeline stops.
                    let remaining = settleDate(started: started).timeIntervalSinceNow
                    if remaining > 0 { try? await Task.sleep(for: .seconds(remaining + 0.05)) }
                    guard !Task.isCancelled else { return }
                    settledToken += 1
                }
            } else {
                content
            }
        }
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            if animatesOnAppear { begin(from: 0) }
        }
        .onChange(of: plain) { old, new in
            guard motion.animation != nil else { return }
            guard animatesChanges else {
                started = nil
                return
            }
            if !old.isEmpty, new.hasPrefix(old) {
                // The text kept growing (an answer being written): carry on from where the front is, so only the
                // new words sweep in.
                let shown = started.map { min(front(at: .now, started: $0), Double(old.count)) } ?? Double(old.count)
                begin(from: shown)
            } else {
                begin(from: 0)
            }
        }
    }

    private func begin(from front: Double) {
        guard motion.animation != nil else { return }
        from = front
        started = Date().addingTimeInterval(front == 0 ? delay : 0)
        settledToken += 1
    }

    /// Characters per second: set by the motion preset, and faster when far behind so long text never waits.
    private var speed: Double {
        let base: Double = switch motion {
        case .calm: 48
        case .snappy: 120
        default: 75
        }
        let behind = Double(plain.count) - from
        return max(base, behind / 1.4)
    }

    private func front(at date: Date, started: Date) -> Double {
        from + max(0, date.timeIntervalSince(started)) * speed
    }

    private func settleDate(started: Date) -> Date {
        started.addingTimeInterval(max(0, Double(plain.count) + Self.edge - from) / speed)
    }

    private func isSettled(at date: Date) -> Bool {
        guard let started else { return true }
        return date >= settleDate(started: started)
    }
}

/// Draws each glyph by how far behind the front it is: hidden ahead of it, then fading in while it drifts a few
/// points from the left, sways and sharpens, then settled. Fully settled lines are drawn whole.
struct BreezeRenderer: TextRenderer {
    var front: Double
    var edge: Double
    /// False with Reduce Motion: only the fade.
    var drifts: Bool

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var index = 0.0
        for line in layout {
            let glyphs = Double(line.reduce(0) { $0 + $1.count })
            if index + glyphs <= front - edge {
                context.draw(line)
                index += glyphs
                continue
            }
            if index >= front { return }
            for run in line {
                for slice in run {
                    defer { index += 1 }
                    let raw = (front - index) / edge
                    guard raw > 0 else { return }
                    guard raw < 1 else {
                        context.draw(slice)
                        continue
                    }
                    let settle = raw * raw * (3 - 2 * raw)
                    var glyph = context
                    glyph.opacity = settle
                    if drifts {
                        let lift = 1 - settle
                        glyph.translateBy(x: -7 * lift, y: sin(index * 0.85 + front * 0.12) * 1.8 * lift)
                        if lift > 0.08 { glyph.addFilter(.blur(radius: 2.2 * lift)) }
                    }
                    glyph.draw(slice)
                }
            }
        }
    }
}
