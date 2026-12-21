import BrowserCore
import DesignSystem
import SwiftUI

/// Setup's living backdrop: soft fields of the brand colors drifting slowly, with gusts of wind streaming
/// along the motif's lines.
///
/// Why: the first minute with a browser sets how it feels; a calm moving sky makes setup feel crafted
/// instead of like a form. Cost: one `Canvas` pass per frame (radial gradients and dashed strokes, no blur
/// filters), only while the setup window is open: 60 fps on the welcome screen, 30 on the steps and in Lightweight
/// Mode. With motion off or Reduce Motion it's one still frame.
struct OnboardingAtmosphere: View {
    let theme: WispTheme
    /// The welcome screen gets the full effect; the steps a quieter one (their card sits on top).
    let intensity: Double
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispLightweight) private var lightweight
    @Environment(\.colorScheme) private var colorScheme
    @State private var start = Date.now

    var body: some View {
        // Motion has its own setting; Lightweight Mode (no glass, blur or shadows) only halves the frame rate.
        let moving = motion.allowsAmbientMotion
        let fast = intensity > 0.8 && !lightweight
        TimelineView(.animation(minimumInterval: fast ? 1 / 60 : 1 / 30, paused: !moving)) { context in
            let time = moving ? context.date.timeIntervalSince(start) : 0
            Canvas { canvas, size in
                drawFields(&canvas, size: size, time: time)
                drawWind(&canvas, size: size, time: time)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var fieldColors: [Color] {
        // Black and white (the default) drifts in soft grays; other Space colors bring their own.
        theme.isAiry ? [Color(white: 0.55), Color(white: 0.8), Color(white: 0.35), Color(white: 0.7)]
            : [theme.accent, theme.top, theme.bottom, theme.accent]
    }

    /// Four big soft circles on slow, different orbits, so the colors keep mixing without ever repeating.
    private func drawFields(_ canvas: inout GraphicsContext, size: CGSize, time: Double) {
        let dark = colorScheme == .dark
        let strength = (dark ? 0.22 : 0.20) * intensity
        let radius = max(size.width, size.height) * 0.55
        let orbits: [(speed: Double, phase: Double, x: Double, y: Double)] = [
            (0.11, 0.0, 0.30, 0.25), (0.08, 2.1, 0.72, 0.30), (0.13, 4.0, 0.55, 0.78), (0.07, 5.3, 0.20, 0.70),
        ]
        for (index, orbit) in orbits.enumerated() {
            let t = time * orbit.speed + orbit.phase
            let center = CGPoint(x: size.width * (orbit.x + 0.16 * sin(t)),
                                 y: size.height * (orbit.y + 0.12 * cos(t * 1.3)))
            let color = fieldColors[index % fieldColors.count]
            let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            canvas.fill(Path(ellipseIn: rect),
                        with: .radialGradient(Gradient(colors: [color.opacity(strength), color.opacity(0)]),
                                              center: center, startRadius: 0, endRadius: radius))
        }
    }

    /// The motif's lines, faint, with brighter dashes flowing along them like gusts.
    private func drawWind(_ canvas: inout GraphicsContext, size: CGSize, time: Double) {
        let lines = WispStreamlinesShape(count: intensity > 0.8 ? 13 : 9).path(in: CGRect(origin: .zero, size: size))
        let dark = colorScheme == .dark
        canvas.stroke(lines, with: .color(theme.accent.opacity((dark ? 0.16 : 0.12) * intensity)), lineWidth: 1.1)
        let gust = StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [90, 340], dashPhase: -time * 70)
        canvas.stroke(lines, with: .color(theme.accent.opacity((dark ? 0.5 : 0.42) * intensity)), style: gust)
        let wisp = StrokeStyle(lineWidth: 1.1, lineCap: .round, dash: [30, 520], dashPhase: -time * 130 + 200)
        canvas.stroke(lines, with: .color(Color.white.opacity((dark ? 0.35 : 0.8) * intensity)), style: wisp)
    }
}

/// One gust sweeping across the window, left to right: the welcome screen's opening beat.
struct GustSweep: View {
    let progress: CGFloat
    let tint: Color

    var body: some View {
        GustShape(progress: progress)
            .stroke(LinearGradient(colors: [tint.opacity(0), tint, .white], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .shadow(color: tint.opacity(0.6), radius: 8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A single curve across the rect, drawn only between `progress - 0.35` and `progress` (so it travels).
struct GustShape: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - 40, y: rect.midY + rect.height * 0.12))
        path.addCurve(to: CGPoint(x: rect.maxX + 40, y: rect.midY - rect.height * 0.16),
                      control1: CGPoint(x: rect.width * 0.35, y: rect.midY - rect.height * 0.22),
                      control2: CGPoint(x: rect.width * 0.62, y: rect.midY + rect.height * 0.2))
        let head = min(max(progress, 0), 1)
        let tail = min(max(progress - 0.35, 0), 1)
        return head > tail ? path.trimmedPath(from: tail, to: head) : Path()
    }
}

/// Text that arrives one letter at a time, each sharpening from a blur as it rises into place.
struct StaggeredText: View {
    let text: String
    let font: Font
    let shown: Bool
    var delayPerLetter = 0.028
    @Environment(\.wispMotion) private var motion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(text.enumerated()), id: \.offset) { index, letter in
                Text(String(letter))
                    .font(font)
                    .opacity(shown ? 1 : 0)
                    .blur(radius: shown ? 0 : 8)
                    .offset(y: shown ? 0 : 14)
                    .animation(motion.expressive?.delay(Double(index) * delayPerLetter), value: shown)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// Blur, scale, slide and fade together: how setup's screens come and go.
struct StepEffect: ViewModifier {
    let opacity: Double
    let blur: CGFloat
    let scale: CGFloat
    let offset: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .blur(radius: blur)
            .scaleEffect(scale)
            .offset(x: offset)
    }

    static let identity = StepEffect(opacity: 1, blur: 0, scale: 1, offset: 0)
}

extension AnyTransition {
    /// A step sliding in from the side it comes from, sharpening as it lands; the old one blurs away.
    static func setupStep(forward: Bool) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: StepEffect(opacity: 0, blur: 10, scale: 0.98, offset: forward ? 60 : -60),
                                         identity: .identity),
                    removal: .modifier(active: StepEffect(opacity: 0, blur: 8, scale: 0.98, offset: forward ? -40 : 40),
                                       identity: .identity))
    }

    /// The welcome screen rushing past you as setup opens.
    static var welcomeExit: AnyTransition {
        .asymmetric(insertion: .modifier(active: StepEffect(opacity: 0, blur: 16, scale: 1.08, offset: 0), identity: .identity),
                    removal: .modifier(active: StepEffect(opacity: 0, blur: 20, scale: 1.14, offset: 0), identity: .identity))
    }

    /// Setup's card coming forward out of the sky.
    static var setupCardEntrance: AnyTransition {
        .modifier(active: StepEffect(opacity: 0, blur: 14, scale: 0.92, offset: 0), identity: .identity)
    }
}
