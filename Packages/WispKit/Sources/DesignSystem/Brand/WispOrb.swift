import BrowserCore
import SwiftUI

/// The assistant as a small lump of glowing, hazy jelly: it drifts when idle, opens into three drops that swing round
/// and melt back together while it thinks, and splits off a droplet for its answer. `OrbBody` (BrowserCore) decides
/// how it moves; this runs the clock and draws it.
///
/// Drawing only: lay the button that makes it clickable over it. It never strays far, so the button can stay put.
///
/// Cost: one small `Canvas`, only redrawn while `runs` is true: 15 times a second when idle, 60 when it's doing
/// something. With motion off or Reduce Motion on it holds still.
public struct WispOrb: View {
    let mood: OrbMood
    let side: Double
    let runs: Bool
    /// Changing it gives the jelly a poke (a key typed in its field).
    let nudge: Int

    @State private var simulation = OrbSimulation()
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispLightweight) private var lightweight

    public init(mood: OrbMood, side: Double = -1, runs: Bool = true, nudge: Int = 0) {
        self.mood = mood
        self.side = side
        self.runs = runs
        self.nudge = nudge
    }

    /// Calm ambles, Snappy hurries. The window times the steps around it with this too.
    public static func speed(_ motion: MotionPreset) -> Double {
        switch motion {
        case .calm: 0.75
        case .snappy: 1.35
        default: 1
        }
    }

    public var body: some View {
        let moving = runs && motion.allowsAmbientMotion
        let resting = mood == .idle || mood == .holding
        // Drifting is slow enough that 15 frames a second look smooth.
        TimelineView(.animation(minimumInterval: resting ? 1.0 / 15 : 1.0 / 60, paused: !moving)) { context in
            let pose = moving
                ? simulation.step(to: context.date, speed: Self.speed(motion), mood: mood, side: side, nudge: nudge)
                : simulation.still(side: side)
            // Centered on the orb's spot, with room for the drops, the droplet and the haze around them.
            let size = resting ? CGSize(width: 130, height: 130) : CGSize(width: 150, height: 180)
            Canvas { canvas, size in
                OrbPainter(pose: pose, center: CGPoint(x: size.width / 2, y: size.height / 2), isPlain: lightweight)
                    .draw(in: &canvas)
            }
            .frame(width: size.width, height: size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // Sized like the orb itself, so it's easy to place; the drawing spills over.
        .frame(width: 2 * OrbBody.restingRadius, height: 2 * OrbBody.restingRadius)
    }
}

/// Moves the jelly on from frame to frame. A plain class on purpose: it changes every frame and must not cause a
/// redraw itself (the `TimelineView` already redraws).
@MainActor
private final class OrbSimulation {
    private var body = OrbBody()
    private var last: Date?
    private var lastNudge = 0

    func step(to date: Date, speed: Double, mood: OrbMood, side: Double, nudge: Int) -> OrbPose {
        if nudge != lastNudge {
            lastNudge = nudge
            body.nudge()
        }
        body.advance(by: last.map { date.timeIntervalSince($0) * speed } ?? 0, mood: mood, side: side)
        last = date
        return body.pose(side: side)
    }

    /// Round and whole where it stopped, or at home if it never moved.
    func still(side: Double) -> OrbPose {
        last = nil
        body.settle()
        return body.pose(side: side)
    }
}

/// The jelly's colors: pearl, a milky white with cool silver in its shade, like Wisp's own silver.
///
/// Why mid-light and not pure white: the orb floats over any page, and white light on a white page doesn't show. The
/// silver haze and the darker rim read on both white and black.
enum OrbPearl {
    static let light = Color(red: 1.00, green: 1.00, blue: 1.00)
    static let milk = Color(red: 0.90, green: 0.92, blue: 0.96)
    static let silver = Color(red: 0.77, green: 0.81, blue: 0.89)
    static let rim = Color(red: 0.55, green: 0.60, blue: 0.72)
    static let haze = Color(red: 0.78, green: 0.83, blue: 0.93)
}

/// Draws one `OrbPose`. The body, the neck and the droplet are painted white, blurred together and cut where they're
/// still half solid, which melts shapes that are close into one (metaballs): that's what makes the piece pull away
/// and pinch off like jelly. The colors go on top of that silhouette.
struct OrbPainter {
    let pose: OrbPose
    /// The orb's spot in the canvas.
    let center: CGPoint
    /// Lightweight Mode: no blur, so no haze and no melting.
    var isPlain = false

    private var orb: CGPoint { CGPoint(x: center.x + pose.offset.x, y: center.y + pose.offset.y) }
    private var drop: CGPoint? { pose.droplet.map { CGPoint(x: center.x + $0.offset.x, y: center.y + $0.offset.y) } }

    private func middle(of bead: OrbPose.Bead) -> CGPoint { CGPoint(x: orb.x + bead.offset.x, y: orb.y + bead.offset.y) }

    /// How much the drops are balls of their own by now, 0 to 1: until they pull free they share the orb's light.
    private var apart: Double {
        guard let bead = pose.beads.first else { return 0 }
        return min(max((hypot(bead.offset.x, bead.offset.y) - 3) / 7, 0), 1)
    }

    func draw(in canvas: inout GraphicsContext) {
        let shapes = self.shapes
        guard !isPlain else {
            for shape in shapes { canvas.fill(shape, with: shading(at: orb, radius: OrbBody.restingRadius)) }
            if let first = shapes.first { canvas.stroke(first, with: .color(OrbPearl.rim.opacity(0.6)), lineWidth: 1) }
            return
        }
        let glow = pose.energy
        // The haze around it, wide then close, and a soft shade right under it so it stands off a white page.
        for (radius, opacity) in [(17.0, 0.40 + 0.40 * glow), (8.0, 0.25 + 0.40 * glow)] {
            canvas.drawLayer { layer in
                layer.addFilter(.blur(radius: radius))
                for shape in shapes {
                    layer.fill(shape, with: .color(OrbPearl.haze.opacity(opacity)))
                    layer.stroke(shape, with: .color(OrbPearl.haze.opacity(opacity)), lineWidth: radius * 0.7)
                }
            }
        }
        canvas.drawLayer { layer in
            layer.addFilter(.blur(radius: 4))
            layer.translateBy(x: 0, y: 2.5)
            for shape in shapes { layer.fill(shape, with: .color(Color(red: 0.16, green: 0.20, blue: 0.30).opacity(0.30))) }
        }
        canvas.drawLayer { body in
            body.opacity = 0.9 // a little see-through
            body.addFilter(.blur(radius: 0.6)) // no hard edge anywhere on it
            body.drawLayer { jelly in
                jelly.drawLayer { silhouette in
                    silhouette.addFilter(.alphaThreshold(min: 0.5, color: .white))
                    silhouette.addFilter(.blur(radius: 4))
                    for shape in shapes { silhouette.fill(shape, with: .color(.white)) }
                }
                jelly.blendMode = .sourceAtop
                paint(in: &jelly)
            }
        }
    }

    /// The colors, kept inside the silhouette by the caller's blend mode.
    private func paint(in jelly: inout GraphicsContext) {
        let r = pose.radius
        let time = pose.clock
        jelly.fill(Path(CGRect(x: orb.x - 400, y: orb.y - 400, width: 800, height: 800)), with: .color(OrbPearl.milk))
        jelly.drawLayer { own in
            own.opacity = 1 - apart
            blob(&own, at: orb, radius: r * (1 + abs(pose.stretch)))
        }
        for bead in pose.beads {
            jelly.drawLayer { own in
                own.opacity = apart
                blob(&own, at: middle(of: bead), radius: bead.radius)
            }
        }
        if let drop, let droplet = pose.droplet {
            // Its own ball only as it lets go; until then it's part of the orb, a bright lump under the surface.
            jelly.drawLayer { own in
                own.opacity = 1 - droplet.neck
                blob(&own, at: drop, radius: droplet.radius)
            }
        }

        jelly.drawLayer { light in
            light.addFilter(.blur(radius: max(r * 0.26, 3)))
            // Shade and light wandering inside on loops out of step, like something stirring in milk.
            for i in 0..<3 {
                let phase = Double(i) * 2.1
                let at = CGPoint(x: orb.x + r * 0.52 * sin(time * (0.7 + 0.13 * Double(i)) + phase),
                                 y: orb.y + r * 0.46 * cos(time * (0.55 + 0.17 * Double(i)) + phase * 1.4))
                light.fill(circle(at, r * 0.36), with: .color((i == 0 ? OrbPearl.rim : OrbPearl.silver).opacity(0.55 * (1 - apart))))
            }
            let core = CGPoint(x: orb.x + r * 0.2 * sin(time * 0.9), y: orb.y + r * (0.26 + 0.1 * cos(time * 1.1)))
            light.fill(circle(core, r * (0.36 + 0.24 * pose.energy)), with: .color(.white.opacity(0.6 + 0.4 * pose.energy)))
            for bead in pose.beads {
                let at = middle(of: bead)
                light.fill(circle(CGPoint(x: at.x, y: at.y + bead.radius * 0.25), bead.radius * 0.45), with: .color(.white.opacity(0.9 * apart)))
            }
            if let drop, let droplet = pose.droplet {
                light.fill(circle(drop, droplet.radius * 0.8), with: .color(.white.opacity(0.9 * droplet.neck)))
            }
        }
        // Wet highlights: they stay toward the light and slip back as it moves.
        jelly.drawLayer { shine in
            shine.addFilter(.blur(radius: 1.3))
            let slip = pose.lean * r * 0.5
            let at = CGPoint(x: orb.x - r * 0.34 + slip, y: orb.y - r * 0.50)
            shine.fill(Path(ellipseIn: CGRect(x: at.x - r * 0.32, y: at.y - r * 0.15, width: r * 0.64, height: r * 0.30)),
                       with: .color(.white.opacity(0.95 * (1 - apart))))
            for bead in pose.beads {
                let at = middle(of: bead), small = bead.radius
                shine.fill(circle(CGPoint(x: at.x - small * 0.3, y: at.y - small * 0.42), small * 0.26), with: .color(.white.opacity(0.95 * apart)))
            }
            if let drop, let droplet = pose.droplet {
                let small = droplet.radius
                shine.fill(circle(CGPoint(x: drop.x - small * 0.3, y: drop.y - small * 0.4), small * 0.24),
                           with: .color(.white.opacity(0.9 * (1 - droplet.neck))))
            }
        }
    }

    /// One ball's light: bright in the middle, silver toward the edge, with a darker rim.
    private func blob(_ context: inout GraphicsContext, at point: CGPoint, radius: Double) {
        context.fill(circle(point, radius * 1.8), with: shading(at: point, radius: radius))
    }

    private func shading(at point: CGPoint, radius: Double) -> GraphicsContext.Shading {
        .radialGradient(Gradient(stops: [.init(color: OrbPearl.light, location: 0),
                                         .init(color: OrbPearl.milk, location: 0.36),
                                         .init(color: OrbPearl.silver, location: 0.56),
                                         .init(color: OrbPearl.rim, location: 0.68),
                                         // Gone past the ball's own edge, so it blends into the neck without a seam.
                                         .init(color: OrbPearl.rim.opacity(0), location: 1)]),
                        center: CGPoint(x: point.x - radius * 0.12, y: point.y - radius * 0.2),
                        startRadius: 0, endRadius: radius * 1.75)
    }

    private func circle(_ center: CGPoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: The silhouette

    /// The body first, then the drops it opens into, and the neck and the droplet while they're out.
    private var shapes: [Path] {
        // Nearly nothing left in the middle (three drops out) is drawn as nothing, not as a speck.
        var shapes = pose.radius > 4 ? [bodyShape] : []
        shapes += pose.beads.map { circle(middle(of: $0), $0.radius) }
        if let drop, let droplet = pose.droplet {
            if droplet.neck > 0.02 { shapes.append(neck(to: drop, droplet)) }
            shapes.append(circle(drop, droplet.radius))
        }
        return shapes
    }

    /// A circle with a few slow ripples running round it, squashed and leaning as the pose says.
    private var bodyShape: Path {
        let time = pose.clock
        let wide = 1 + pose.stretch
        let ripple = 0.03 + 0.025 * pose.energy
        var path = Path()
        let points = 56
        for i in 0..<points {
            let angle = Double(i) / Double(points) * 2 * .pi
            let wave = sin(2 * angle + time * 1.3) + 0.8 * sin(3 * angle - time * 1.7 + 1) + 0.45 * sin(4 * angle + time * 2.3 + 2)
            let r = pose.radius * (1 + ripple * wave)
            let y = sin(angle) * r / wide
            // The top trails behind and the bottom leads.
            let x = cos(angle) * r * wide - pose.lean * y * 0.7
            let point = CGPoint(x: orb.x + x, y: orb.y + y)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// The strand between the orb and the droplet, wide where it leaves and thinnest in the middle.
    private func neck(to drop: CGPoint, _ droplet: OrbPose.Droplet) -> Path {
        let dx = drop.x - orb.x, dy = drop.y - orb.y
        let length = max(hypot(dx, dy), 0.01)
        let across = CGPoint(x: -dy / length, y: dx / length)
        func point(_ along: Double, _ width: Double) -> CGPoint {
            CGPoint(x: orb.x + dx * along + across.x * width, y: orb.y + dy * along + across.y * width)
        }
        let a = pose.radius * 0.62 * droplet.neck, b = droplet.radius * 0.85 * droplet.neck, waist = 1 + 7 * droplet.neck
        var path = Path()
        path.move(to: point(0, a))
        path.addQuadCurve(to: point(1, b), control: point(0.6, waist * 0.6))
        path.addLine(to: point(1, -b))
        path.addQuadCurve(to: point(0, -a), control: point(0.6, -waist * 0.6))
        path.closeSubpath()
        return path
    }
}
