import AppKit
import SwiftUI

/// Wisp's silver: a polished, cool metal for the Silver Space color and for brand surfaces that should shine
/// (the Tools menu's lit row and headings).
///
/// Why: black and white is Wisp's own look, but people asked for an accent with more life than graphite and less
/// shout than a color. Silver keeps the page the most colorful thing on screen and still feels finished. The sheen
/// is a gradient (no image to load), and its shine only moves when motion is allowed.
public extension WispPalette {
    /// The silver accent: steel in light mode (dark enough for white labels and switch knobs), brighter silver in
    /// dark mode (still dark enough for a white knob to show).
    static let silver = Color(nsColor: NSColor(name: "WispSilver") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.62, green: 0.65, blue: 0.70, alpha: 1)
            : NSColor(srgbRed: 0.46, green: 0.49, blue: 0.54, alpha: 1)
    })

    /// Brushed metal, top-left to bottom-right: soft bands of light and shade, like light across polished silver.
    /// Light in light mode (ink text sits on it), deep gunmetal in dark mode (white text sits on it).
    static func silverSheen(dark: Bool) -> LinearGradient {
        let stops: [Double] = dark ? [0.30, 0.42, 0.32, 0.46, 0.33] : [0.80, 0.95, 0.84, 0.97, 0.82]
        return LinearGradient(colors: stops.map { Color(red: $0 - 0.015, green: $0, blue: $0 + 0.025) },
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Silver for text and small marks: a bright metal gradient that reads on glass in both modes.
    static func silverInk(dark: Bool) -> LinearGradient {
        let stops: [Double] = dark ? [0.66, 0.92, 0.72] : [0.38, 0.58, 0.40]
        return LinearGradient(colors: stops.map { Color(red: $0 - 0.015, green: $0, blue: $0 + 0.03) },
                              startPoint: .leading, endPoint: .trailing)
    }
}

/// Liquid silver: a lit row that looks like molten metal. Soft pools of light and shade drift slowly across it, the
/// brightest pool leans toward the pointer, and a faint silver aura glows around it.
///
/// Why: a shine that sweeps across every time you point at something gets old fast. Liquid metal that barely moves
/// while you rest on it feels alive without asking for attention. It's drawn with one `Canvas` (no images), only
/// exists while something is lit, and holds still when motion is off or Reduce Motion is on.
public struct WispLiquidSilver<S: InsettableShape>: View {
    let shape: S
    /// Where the pointer is, in the view's own coordinates; the brightest pool drifts toward it.
    let pointer: CGPoint?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.wispMotion) private var motion
    @State private var start = Date()
    @State private var follower = LiquidFollower()
    @State private var shown = false

    public init(_ shape: S, pointer: CGPoint? = nil) {
        self.shape = shape
        self.pointer = pointer
    }

    public var body: some View {
        let dark = colorScheme == .dark
        let moving = motion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !moving)) { context in
            let time = moving ? context.date.timeIntervalSince(start) : 0
            Canvas { canvas, size in
                let focus = follower.step(toward: pointer?.x ?? size.width * 0.3, smoothly: moving)
                Self.draw(in: &canvas, size: size, time: time, focus: focus, dark: dark)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.30 : 0.85),
                                                            .white.opacity(dark ? 0.04 : 0.25)],
                                                   startPoint: .top, endPoint: .bottom), lineWidth: 0.75))
        .background {
            // The aura: a soft silver glow just outside the edge.
            shape.fill(dark ? Color(white: 0.85) : Color(red: 0.55, green: 0.60, blue: 0.68))
                .blur(radius: 7)
                .opacity(dark ? 0.22 : 0.40)
        }
        .opacity(shown ? 1 : 0)
        .allowsHitTesting(false)
        .onAppear { withMotion(motion) { shown = true } }
    }

    /// Paints the metal: the sheen as a base, then blurred pools of shade and light that wander on slow, out-of-step
    /// loops (each 7–11 s), so it never looks like it repeats.
    private static func draw(in canvas: inout GraphicsContext, size: CGSize, time: Double, focus: CGFloat, dark: Bool) {
        let rect = CGRect(origin: .zero, size: size)
        let base: [Double] = dark ? [0.30, 0.38, 0.31, 0.40, 0.32] : [0.82, 0.93, 0.85, 0.95, 0.83]
        canvas.fill(Path(rect), with: .linearGradient(
            Gradient(colors: base.map { Color(red: $0 - 0.015, green: $0, blue: $0 + 0.025) }),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))

        let light = Color.white.opacity(dark ? 0.20 : 0.75)
        let shade = dark ? Color.black.opacity(0.28) : Color(red: 0.50, green: 0.54, blue: 0.60).opacity(0.32)
        // (x, y, width, speed, phase, color)
        let pools: [(Double, Double, Double, Double, Double, Color)] = [
            (0.15, 0.65, 0.30, 0.55, 0.0, shade),
            (0.55, 0.30, 0.34, 0.70, 2.1, shade),
            (0.85, 0.70, 0.28, 0.62, 4.0, shade),
            (0.35, 0.25, 0.26, 0.80, 1.3, light),
            (0.72, 0.40, 0.22, 0.90, 3.4, light)
        ]
        canvas.drawLayer { layer in
            layer.addFilter(.blur(radius: size.height * 0.38))
            for (x, y, width, speed, phase, color) in pools {
                let cx = size.width * (x + 0.10 * sin(time * speed * 0.9 + phase))
                let cy = size.height * (y + 0.30 * sin(time * speed * 0.7 + phase * 1.7))
                let w = size.width * width * (1 + 0.15 * sin(time * speed + phase))
                let h = size.height * 1.1
                layer.fill(Path(ellipseIn: CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)), with: .color(color))
            }
            // The brightest pool, which follows the pointer.
            let w = max(size.height * 2.2, size.width * 0.22)
            let cy = size.height * (0.35 + 0.12 * sin(time * 0.8))
            layer.fill(Path(ellipseIn: CGRect(x: focus - w / 2, y: cy - size.height * 0.5, width: w, height: size.height)),
                       with: .color(.white.opacity(dark ? 0.26 : 0.9)))
        }
    }
}

/// Eases the pointer's pool toward the pointer a little each frame, so it trails like something heavy and wet
/// instead of snapping. A plain class on purpose: it's per-view scratch state that changes every frame, and it must
/// not trigger a redraw itself (the `TimelineView` already redraws).
@MainActor
private final class LiquidFollower {
    private var value: CGFloat?

    func step(toward target: CGFloat, smoothly: Bool) -> CGFloat {
        guard smoothly, let current = value else {
            value = target
            return target
        }
        let next = current + (target - current) * 0.08
        value = next
        return next
    }
}
