import BrowserCore
import DesignSystem
import SwiftUI

/// Switching Spaces in the sidebar: the old Space's tabs slide out one side while the new Space's slide in from the
/// other, side by side like turning pages. While they move they stretch and blur a little, with a gust of wind lines
/// trailing behind them.
///
/// Why a custom transition: it reads the direction from the model when it runs. The leaving list's transition was
/// set up before the switch, so a direction captured then would be stale and that list would leave the wrong way.
/// The movement itself comes from the `withMotion` animation around the switch, so the motion setting applies; with
/// Reduce Motion it's a plain fade (`slides` false), and Lightweight Mode skips the blur.
struct SpaceSlideTransition: Transition {
    let model: BrowserWindowModel
    let width: CGFloat
    let slides: Bool
    let blurs: Bool

    /// Space between the two lists while they pass each other.
    static let gap: CGFloat = 24

    func body(content: Content, phase: TransitionPhase) -> some View {
        // +1: the new Space comes in from the right and everything moves left.
        let direction = CGFloat(model.spaceSwitchDirection)
        // 1 while off to the side, 0 in place; the animation runs it between the two.
        let away: CGFloat = phase.isIdentity ? 0 : 1
        let side: CGFloat = phase == .willAppear ? direction : -direction
        // The trailing side of the movement, where the smear and the wind go.
        let anchor: UnitPoint = direction > 0 ? .leading : .trailing
        content
            .overlay {
                if slides { WindStreaks(direction: direction).opacity(Double(away)) }
            }
            .scaleEffect(x: slides ? 1 + 0.07 * away : 1, y: 1, anchor: anchor)
            .blur(radius: slides && blurs ? 5 * away : 0)
            .offset(x: slides ? side * (width + Self.gap) * away : 0)
            .opacity(slides ? 1 - 0.35 * away : 1 - away)
    }
}

/// The gust: thin wind lines, faint at the front of the movement and strongest behind it.
private struct WindStreaks: View {
    let direction: CGFloat

    var body: some View {
        WindStreaksShape()
            .stroke(LinearGradient(colors: [Color.primary.opacity(0), Color.primary.opacity(0.32)],
                                   startPoint: direction > 0 ? .leading : .trailing,
                                   endPoint: direction > 0 ? .trailing : .leading),
                    style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Short, uneven wind lines down the whole list, each with a slight wave, so they read as moving air, not a grid.
private struct WindStreaksShape: Shape {
    /// (height, start, end) as fractions of the list's size.
    private static let lines: [(CGFloat, CGFloat, CGFloat)] = [
        (0.05, 0.30, 0.96), (0.12, 0.04, 0.70), (0.21, 0.42, 1.00), (0.31, 0.10, 0.82),
        (0.43, 0.34, 0.98), (0.56, 0.02, 0.64), (0.70, 0.26, 0.92), (0.85, 0.08, 0.72),
    ]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (height, start, end) in Self.lines {
            let y = rect.minY + rect.height * height
            let from = rect.minX + rect.width * start
            let to = rect.minX + rect.width * end
            path.move(to: CGPoint(x: from, y: y))
            path.addCurve(to: CGPoint(x: to, y: y - 3),
                          control1: CGPoint(x: from + (to - from) * 0.35, y: y - 5),
                          control2: CGPoint(x: from + (to - from) * 0.65, y: y + 4))
        }
        return path
    }
}
