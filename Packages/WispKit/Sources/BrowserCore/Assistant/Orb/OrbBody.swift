import CoreGraphics
import Foundation

/// One moment of the orb, ready to draw: where it is (from its corner spot, y down), how it's squashed, and the
/// droplet if one is out.
public struct OrbPose: Equatable, Sendable {
    public struct Droplet: Equatable, Sendable {
        public var offset: CGPoint
        public var radius: Double
        /// How much jelly still ties it to the orb: 1 is a thick neck, 0 is let go.
        public var neck: Double
    }

    public var offset: CGPoint = .zero
    public var radius: Double = OrbBody.restingRadius
    /// Along x: 0.2 is 20% wider (and as much flatter, so it keeps its volume), negative is tall and thin.
    public var stretch: Double = 0
    /// How far its top trails behind its bottom, in radiuses.
    public var lean: Double = 0
    /// How lit up it is, 0 to 1.
    public var energy: Double = 0.4
    /// The orb's own time, for its surface and inner light.
    public var clock: Double = 0
    public var droplet: Droplet?
    /// The drops it opens into while it thinks. Empty once they've melted back into one.
    public var beads: [Bead] = []

    /// One of those drops, from the orb's middle.
    public struct Bead: Equatable, Sendable {
        public var offset: CGPoint
        public var radius: Double
    }

    public init() {}
}

/// The orb as a lump of jelly: its place, width and lean each follow their target on a loose spring, so it lags,
/// stretches and wobbles to a stop, and moves from one mood to the next without a jump.
///
/// Why springs instead of keyframes: the moods change whenever the user or the model does something, in the middle
/// of any movement. Pure math here, so the motion can be tested without drawing anything.
public struct OrbBody: Equatable, Sendable {
    public static let restingRadius: Double = 17
    /// How long the droplet takes to split off and land, and to come back, at normal speed.
    public static let divideDuration: Double = 1.05
    public static let absorbDuration: Double = 0.85
    /// The part of coming back the droplet waits where it landed, while the answer shrinks into it.
    private static let absorbWait: Double = 0.3

    /// Where the droplet lands, from the orb's spot. The answer grows from here. `side` is -1 when the field and the
    /// answer open to the left, 1 to the right.
    public static func landing(side: Double) -> CGPoint { CGPoint(x: -12 * side, y: 46) }

    /// One thought, over and over: whole (0), open (1), whole. Slow enough to feel like a breath.
    public static let thoughtDuration: Double = 2.4
    static func thought(_ time: Double) -> Double { 0.5 - 0.5 * cos(time / thoughtDuration * 2 * .pi) }

    private struct Spring: Equatable, Sendable {
        var value: Double
        var velocity: Double = 0

        mutating func follow(_ target: Double, stiffness: Double, damping: Double, dt: Double) {
            velocity += ((target - value) * stiffness - velocity * damping) * dt
            value += velocity * dt
        }
    }

    private var x = Spring(value: 0)
    private var y = Spring(value: 0)
    private var stretch = Spring(value: 0)
    private var lean = Spring(value: 0)
    private var radius = Spring(value: OrbBody.restingRadius)
    /// How far it has come apart: 0 is one lump, 1 is three drops with nothing left in the middle.
    private var apart = Spring(value: 0)
    /// How far round the drops are. They swing fastest while they're out, like someone turning a thought over.
    private var turn = 0.0
    private var energy = 0.4
    private var clock = 0.0
    private var mood = OrbMood.idle
    private var moodClock = 0.0

    public init() {}

    /// Moves on by `seconds`. A long pause (the window was behind another) counts as one short frame, so it carries on
    /// from where it was. `side` is the way the field and the answer open (see `landing`).
    public mutating func advance(by seconds: Double, mood: OrbMood, side: Double = -1) {
        if mood != self.mood {
            self.mood = mood
            moodClock = 0
        }
        var left = min(max(seconds, 0), 1.0 / 12)
        // Small fixed steps keep the springs steady at any frame rate.
        while left > 0 {
            let dt = min(left, 1.0 / 120)
            step(dt, side: side)
            left -= dt
        }
    }

    /// A little jiggle: a key was typed, or it was poked.
    public mutating func nudge(_ strength: Double = 1) { stretch.velocity += 1.6 * strength }

    /// Whole, round and at rest where it is. For when the clock stops (the window is no longer in front): it could be
    /// caught in three drops or half squashed, and would stay that way.
    public mutating func settle() {
        for spring in [\OrbBody.x, \.y, \.stretch, \.lean, \.radius, \.apart] as [WritableKeyPath<OrbBody, Spring>] {
            self[keyPath: spring].velocity = 0
        }
        stretch.value = 0
        lean.value = 0
        radius.value = Self.restingRadius
        apart.value = 0
        energy = 0.4
        if mood == .working || mood == .dividing || mood == .absorbing { mood = .idle }
    }

    private mutating func step(_ dt: Double, side: Double) {
        clock += dt
        moodClock += dt
        let target = target(side: side)
        x.follow(target.x, stiffness: 90, damping: 14, dt: dt)
        y.follow(target.y, stiffness: 110, damping: 13, dt: dt)
        // Moving makes it long, stopping lets it swing back past round.
        let pull = min(abs(x.velocity) / 620, 0.24) - min(abs(y.velocity) / 620, 0.2)
        stretch.follow(target.stretch + pull, stiffness: 190, damping: 9, dt: dt)
        lean.follow(min(max(-x.velocity / 420, -0.42), 0.42), stiffness: 120, damping: 9, dt: dt)
        radius.follow(target.radius, stiffness: 150, damping: 13, dt: dt)
        apart.follow(mood == .working ? Self.thought(moodClock) : 0, stiffness: 130, damping: 20, dt: dt)
        turn += dt * (1.1 + 3.6 * min(max(apart.value, 0), 1))
        energy += (target.energy - energy) * min(1, dt * 4)
    }

    private struct Target { var x = 0.0, y = 0.0, stretch = 0.0, radius = OrbBody.restingRadius, energy = 0.4 }

    private func target(side: Double) -> Target {
        switch mood {
        case .idle:
            // Two slow loops out of step, so it never seems to repeat, and a look around every 11 seconds.
            let look = clock.truncatingRemainder(dividingBy: 11)
            let glance = look > 8 && look < 9.4 ? sin((look - 8) / 1.4 * .pi) : 0
            return Target(x: 4.5 * sin(clock * 0.62) + 2 * sin(clock * 1.07 + 1.3) + 8 * glance * side,
                          y: 3.4 * sin(clock * 0.83 + 0.6) + 1.2 * sin(clock * 1.41) - 2 * glance,
                          stretch: 0.035 * sin(clock * 1.2),
                          radius: Self.restingRadius + 0.7 * sin(clock * 0.9),
                          energy: 0.42 + 0.14 * sin(clock * 0.9))
        case .attentive:
            return Target(radius: 13.5 + 0.3 * sin(clock * 2), energy: 0.7)
        case .working:
            // The drops do the moving (`thought`); it lights up as they come back together.
            return Target(radius: 16, energy: 1 - 0.25 * Self.thought(moodClock))
        case .dividing:
            // It gathers itself wide and low, then springs up, lighter, as the piece drops.
            let t = moodClock / Self.divideDuration
            return t < 0.34
                ? Target(y: 2, stretch: 0.08, radius: 18.5, energy: 1)
                : Target(y: t < 0.62 ? -3 : 0, stretch: t < 0.62 ? -0.12 : 0, radius: 14, energy: 0.8)
        case .holding:
            return Target(x: 2 * sin(clock * 0.6), y: 1.6 * sin(clock * 0.8), radius: 14 + 0.4 * sin(clock * 0.9),
                          energy: 0.4 + 0.1 * sin(clock * 0.9))
        case .absorbing:
            let t = moodClock / Self.absorbDuration
            return t < 0.8 ? Target(y: 2, stretch: -0.06, radius: 14, energy: 0.6)
                            : Target(stretch: 0.14, radius: 18.5, energy: 0.8)
        }
    }

    public func pose(side: Double = -1) -> OrbPose {
        var pose = OrbPose()
        pose.offset = CGPoint(x: x.value, y: y.value)
        // What's in the middle goes out into the drops, and comes back with them.
        pose.radius = radius.value * (1 - min(max(apart.value, 0), 1))
        pose.stretch = min(max(stretch.value, -0.32), 0.42)
        pose.lean = lean.value
        pose.energy = energy
        pose.clock = clock
        pose.beads = beads
        switch mood {
        case .dividing: pose.droplet = Self.droplet(at: moodClock / Self.divideDuration, from: pose.offset, side: side)
        // Coming back is the same trip the other way, from the landing.
        case .absorbing: pose.droplet = Self.droplet(at: 1 - (moodClock - Self.absorbWait) / (Self.absorbDuration - Self.absorbWait), from: pose.offset, side: side)
        default: break
        }
        return pose
    }

    /// Three equal drops, a third of a turn from each other, as far out as it's open now.
    private var beads: [OrbPose.Bead] {
        let out = min(max(apart.value, 0), 1.1)
        guard out > 0.02 else { return [] }
        return (0..<3).map { i in
            let angle = turn + Double(i) * 2 * .pi / 3
            return .init(offset: CGPoint(x: cos(angle) * 14.5 * out, y: sin(angle) * 14.5 * out), radius: 8.2)
        }
    }

    /// The droplet `progress` (0 to 1) of the way from inside the orb to where it lands: it swells at the bottom of the
    /// orb, pulls away on a neck that thins and snaps, then falls into place.
    static func droplet(at progress: Double, from orb: CGPoint, side: Double) -> OrbPose.Droplet {
        let p = min(max(progress, 0), 1)
        let swell = smooth(p / 0.36)
        let fall = smooth((p - 0.3) / 0.58)
        let start = CGPoint(x: orb.x, y: orb.y + 6 * swell)
        let end = landing(side: side)
        return .init(offset: CGPoint(x: start.x + (end.x - start.x) * fall, y: start.y + (end.y - start.y) * fall),
                     radius: 4 + 6 * swell, neck: 1 - smooth((p - 0.46) / 0.36))
    }

    private static func smooth(_ value: Double) -> Double {
        let t = min(max(value, 0), 1)
        return t * t * (3 - 2 * t)
    }
}
