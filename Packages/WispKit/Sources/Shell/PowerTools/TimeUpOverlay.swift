import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowModel {
    /// A site's daily time just ran out on the selected tab: the page blows away in the wind, then the
    /// tab shows "That's your time for today" (with five more minutes, if you need them).
    func timeRanOut(_ limit: SiteTimeLimit) {
        guard isEnabled(.focus), timeUp == nil, appPage == nil, let tab = selectedTab,
              liveWebView(for: tab.id) != nil else { return }
        let controller = controller(for: tab)
        guard !controller.isShowingFocusBlock else { return }
        guard motion.allowsAmbientMotion else {
            controller.reload()
            return
        }
        let state = TimeUpState(tabID: tab.id, site: limit.site, start: .now)
        timeUp = state
        Task {
            try? await Task.sleep(for: .seconds(TimeUpOverlay.sweep))
            controller.reload()
            try? await Task.sleep(for: .seconds(0.7))
            if timeUp?.id == state.id { withMotion(motion) { timeUp = nil } }
        }
    }
}

/// The blow-away: the page's own background sweeps across it from the left behind a soft, wispy front, so the page looks carried off by the wind.
struct TimeUpOverlay: View {
    let start: Date
    /// How long the sweep takes.
    static let sweep = 1.5

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .textBackgroundColor))
            .mask(TimeUpMask(start: start))
            .contentShape(Rectangle())
            .accessibilityLabel("Time's up for this site today")
    }
}

private func strandNoise(_ index: Int, _ salt: Int) -> Double {
    let x = sin(Double(index * 127 + salt * 311) * 12.9898) * 43758.5453
    return x - x.rounded(.down)
}

private func smoothstep(_ from: Double, _ to: Double, _ x: Double) -> Double {
    let t = min(max((x - from) / (to - from), 0), 1)
    return t * t * (3 - 2 * t)
}

/// A soft wind front that sweeps over the page when a daily limit expires.
private struct TimeUpMask: View {
    let start: Date

    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSince(start)
            Canvas { canvas, size in
                Self.draw(in: &canvas, size: size, time: time)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    /// How far the front has come at height `y` (points from the window's left edge).
    static func front(y: Double, width: Double, time: Double) -> Double {
        let progress = smoothstep(0, TimeUpOverlay.sweep, time)
        let time = time + 1.9 // Keep the original wave phase.
        let ragged = 46 * sin(y / 47 + time * 2.6) + 28 * sin(y / 19 - time * 4.1 + 1.3) + 18 * sin(y / 9 + time * 7)
        return -0.3 * width + progress * 1.6 * width + ragged * (1 - progress * 0.5)
    }

    static func draw(in canvas: inout GraphicsContext, size: CGSize, time: Double) {
        guard time < TimeUpOverlay.sweep else {
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            return
        }
        guard time > 0 else { return }
        // Everything behind the ragged front, as one shape (reaching past the window's edges so the blur below
        // only softens the front), blurred into a misty edge.
        var region = Path()
        region.move(to: CGPoint(x: -120, y: -120))
        var y = -120.0
        while y <= size.height + 120 {
            region.addLine(to: CGPoint(x: Self.front(y: y, width: size.width, time: time), y: y))
            y += 6
        }
        region.addLine(to: CGPoint(x: -120, y: size.height + 120))
        region.closeSubpath()
        canvas.drawLayer { layer in
            layer.addFilter(.blur(radius: 30))
            layer.fill(region, with: .color(.white))
        }
        let feather = 120.0
        // Wisps reaching out ahead of the front, so its edge reads as blown mist, not a wipe.
        for index in 0..<70 {
            let wy = size.height * strandNoise(index, 31)
            let front = Self.front(y: wy, width: size.width, time: time)
            let reach = 60 + 220 * strandNoise(index, 32)
            let start = front - feather * 0.6
            guard start + reach > 0 else { continue }
            var line = Path()
            line.move(to: CGPoint(x: start, y: wy))
            line.addCurve(to: CGPoint(x: start + reach, y: wy + 10 * sin(Double(index) + time * 3)),
                          control1: CGPoint(x: start + reach * 0.35, y: wy - 6),
                          control2: CGPoint(x: start + reach * 0.7, y: wy + 6))
            canvas.stroke(line, with: .linearGradient(Gradient(colors: [.white.opacity(0.4), .white.opacity(0)]),
                                                      startPoint: CGPoint(x: start, y: wy),
                                                      endPoint: CGPoint(x: start + reach, y: wy)),
                          style: StrokeStyle(lineWidth: 0.8 + 2.2 * strandNoise(index, 33), lineCap: .round))
        }
    }
}
