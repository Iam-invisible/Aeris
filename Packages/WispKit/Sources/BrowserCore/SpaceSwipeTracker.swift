import Foundation

/// Turns a two-finger trackpad swipe over the sidebar into "next/previous Space", once per gesture.
///
/// Why it's its own type: the rules (mostly sideways, far enough, only once) are easy to get subtly wrong,
/// and here they're unit-tested without a trackpad. Mostly-vertical scrolls are left alone so the tab list
/// still scrolls.
public struct SpaceSwipeTracker: Sendable {
    public enum Phase: Sendable { case began, changed, ended }

    public struct Result: Equatable, Sendable {
        /// Swallow the event (it's part of a sideways swipe).
        public var consume: Bool
        /// +1 for the next Space, -1 for the previous one; set once per gesture.
        public var offset: Int?
    }

    /// Points of sideways finger travel before the Space changes.
    public static let threshold = 40.0

    private var dx = 0.0
    private var dy = 0.0
    private var isHorizontal = false
    private var isVertical = false
    private var fired = false

    public init() {}

    /// - Parameters:
    ///   - fingerDX: how far the fingers moved right (negative: left), regardless of the scroll direction setting.
    ///   - fingerDY: how far they moved down.
    public mutating func handle(_ phase: Phase, fingerDX: Double, fingerDY: Double) -> Result {
        if phase == .began { self = SpaceSwipeTracker() }
        if phase == .ended {
            let consume = isHorizontal
            self = SpaceSwipeTracker()
            return Result(consume: consume, offset: nil)
        }
        guard !isVertical else { return Result(consume: false, offset: nil) }
        dx += fingerDX
        dy += fingerDY
        // Decide the direction once, from the first few points of travel, and stick to it.
        if !isHorizontal {
            guard abs(dx) + abs(dy) >= 6 else { return Result(consume: false, offset: nil) }
            guard abs(dx) > abs(dy) * 1.5 else {
                isVertical = true
                return Result(consume: false, offset: nil)
            }
            isHorizontal = true
        }
        guard !fired, abs(dx) >= Self.threshold else { return Result(consume: true, offset: nil) }
        fired = true
        // Fingers moving left bring in the Space on the right, like turning a page.
        return Result(consume: true, offset: dx < 0 ? 1 : -1)
    }
}
