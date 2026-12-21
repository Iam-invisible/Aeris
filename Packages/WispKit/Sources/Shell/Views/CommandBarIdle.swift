import BrowserCore
import DesignSystem
import SwiftUI

/// The empty command bar, waiting: it glows in the new Apple Intelligence look (white light, gold and blue). Light hugs the whole edge and blooms softly
/// outward, shimmering in place (brighter here, softer there) and slowly breathing. Nothing runs around the edge.
///
/// How it's built, like Apple's own glow: the same ring stroked four times with an angular gradient, from a crisp lit
/// edge to a wide soft bloom (each wider and more blurred than the last), so the light falls off the way real light
/// does. It's SwiftUI shapes with `.blur`, not a `Canvas`, because a canvas cuts its blur off at its own edges (the
/// first version showed hard edges where the glow ended).
///
/// Only shown while "Ask in the bar" is on: the glow is the sign that the bar can answer.
///
/// Cost: redrawn at most 30 times a second, only while the bar is empty (or answering), its window is in front, and
/// for `awakeFor` seconds after it opened, emptied, answered or was pointed at; then it fades out and stops drawing. Nothing moves with motion
/// off or Reduce Motion on.
struct CommandBarIdle<S: InsettableShape>: View {
    let shape: S
    /// Turn it off (typing) and it fades out.
    let isActive: Bool
    /// The assistant is answering in the bar: it stays lit until the answer is done, typing or not.
    var isThinking = false
    /// Bumped by the panel when the pointer comes over the bar, to wake it again.
    let wake: Int

    @State private var awake = true
    @State private var start = Date()
    @Environment(\.wispMotion) private var motion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlActiveState) private var activeState

    /// How long it moves before it rests, in seconds.
    static var awakeFor: Double { 30 }

    var body: some View {
        let running = ((isActive && awake) || isThinking) && motion.allowsAmbientMotion && activeState == .key
        ZStack {
            if running {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let time = context.date.timeIntervalSince(start)
                    CommandBarGlow(shape: shape, time: time, dark: scheme == .dark)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.7), value: running)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: TaskKey(isActive: isActive, isThinking: isThinking, wake: wake)) {
            guard isActive else { return }
            awake = true
            try? await Task.sleep(for: .seconds(Self.awakeFor))
            if !Task.isCancelled { awake = false }
        }
    }

    private struct TaskKey: Equatable {
        let isActive: Bool
        let isThinking: Bool
        let wake: Int
    }
}

/// One frame of the glow: four strokes of the same ring, crisp to soft, in the new Apple Intelligence look. Internal
/// (not private) so it can be rendered on its own to check it.
struct CommandBarGlow<S: InsettableShape>: View {
    let shape: S
    let time: Double
    let dark: Bool

    /// The new Apple Intelligence look (iOS 27 / macOS 27 Siri, WWDC 2026 art): bright white light with warm gold on
    /// one side and cool blue on the other where it catches, like light through glass. Gold and blue sit opposite each
    /// other around the ring, with white light between. The user picked these over white and over the older
    /// purple-pink-orange glow.
    static var palette: [Color] {
        [Color(red: 0.96, green: 0.71, blue: 0.34),   // gold #F5B556
         Color(red: 1.00, green: 0.91, blue: 0.76),   // warm light #FFE8C2
         Color(red: 1.00, green: 1.00, blue: 1.00),   // white
         Color(red: 0.62, green: 0.72, blue: 1.00),   // ice blue #9EB8FF
         Color(red: 0.30, green: 0.42, blue: 1.00),   // blue #4D6BFF
         Color(red: 0.80, green: 0.85, blue: 1.00),   // pale blue #CCD9FF
         Color(red: 1.00, green: 1.00, blue: 1.00),   // white
         Color(red: 1.00, green: 0.86, blue: 0.62)]   // light gold #FFDB9E
    }

    /// How far past the bar the colors are painted, so the wider strokes have color to show.
    private static var pad: CGFloat { 24 }

    var body: some View {
        // Eases in over the first 1.2 s, then breathes slowly (5 s).
        let fadeIn = min(1, time / 1.2)
        let breath = 0.5 + 0.5 * sin(time * 2 * .pi / 5 - .pi / 2)
        let strength = (0.72 + 0.28 * breath) * fadeIn
        GeometryReader { proxy in
            let pad = Self.pad
            let size = CGSize(width: proxy.size.width + pad * 2, height: proxy.size.height + pad * 2)
            ZStack {
                // The bloom: wide and very soft, reaching well past the bar.
                layer(size, stroke: 16, blur: 28, opacity: (dark ? 0.6 : 0.75) * strength)
                // The glow.
                layer(size, stroke: 9, blur: 12, opacity: (dark ? 0.75 : 0.85) * strength)
                // The light hugging the edge: whiter in dark mode, like the hot core of the light.
                layer(size, stroke: 4, blur: 3.5, opacity: 0.85 * strength, whiten: dark ? 0.5 : 0)
                // The lit edge itself: near-white in dark mode; in light mode it keeps its gold and blue, since white
                // doesn't show on a white page.
                colors(size, whiten: dark ? 0.7 : 0)
                    .mask(shape.strokeBorder(lineWidth: 1.5).padding(pad))
                    .opacity(0.9 * strength)
            }
            .frame(width: size.width, height: size.height)
            .offset(x: -pad, y: -pad)
        }
    }

    /// One stroke of the ring, painted with the colors and softened.
    private func layer(_ size: CGSize, stroke: CGFloat, blur: CGFloat, opacity: Double, whiten: Double = 0) -> some View {
        colors(size, whiten: whiten)
            .mask(shape.stroke(lineWidth: stroke).padding(Self.pad))
            .blur(radius: blur)
            .opacity(opacity)
    }

    /// The colors, swept around a square and then stretched to the bar's shape. Swept around the wide bar directly,
    /// they bunched up in the middle of its long edges (the angle changes fastest there) and stretched at its ends.
    private func colors(_ size: CGSize, whiten: Double = 0) -> some View {
        gradient(whiten: whiten)
            .frame(width: size.height, height: size.height)
            .scaleEffect(x: size.width / max(size.height, 1), y: 1)
            .frame(width: size.width, height: size.height)
    }

    /// The colors around the ring. Each one brightens and softens on its own slow, out-of-step rhythm, and the ring
    /// turns very slowly (a lap every 40 s), so the colors drift and shimmer in place rather than running.
    /// - Parameter whiten: how far each color is mixed toward white (0 keeps it, 1 is white).
    private func gradient(whiten: Double) -> AngularGradient {
        let colors = Self.palette.map { whiten > 0 ? $0.mix(with: .white, by: whiten) : $0 }
        let count = colors.count
        let stops = (0...count).map { index -> Gradient.Stop in
            // The last stop repeats the first, so there's no seam where the ring closes.
            let i = index % count
            let speed = 0.31 + 0.07 * Double(i % 3)
            let phase = Double(i) * 1.7
            let level = 0.5 + 0.5 * sin(time * speed * 2 * .pi / 3 + phase)
            return .init(color: colors[i].opacity(0.55 + 0.45 * level), location: Double(index) / Double(count))
        }
        return AngularGradient(stops: stops, center: .center, angle: .degrees(time * 9))
    }
}
