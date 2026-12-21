import SwiftUI

/// The assistant thinking: three thin wind lines with gusts of the window's tint blowing through them, and a soft
/// light sweeping across the label ("Thinking", "Looking at your tabs…").
///
/// Why: a spinner says "loading"; this says "the assistant is working", in the brand's own language (the
/// wind-line motif and the breeze its words arrive on, `BreezeText`). It's one `Canvas` redrawn by a
/// `TimelineView`, only while on screen.
///
/// Respects the motion setting: Calm is slower and Snappy quicker; with motion off or Reduce Motion on the lines
/// and label sit still, half lit.
public struct WispThinking: View {
    /// How big it is: the small one fits a row (a download's name), the large one a sheet's empty space.
    public enum Size: Sendable {
        case small, regular, large

        var lines: CGSize {
            switch self {
            case .small: CGSize(width: 18, height: 10)
            case .regular: CGSize(width: 26, height: 14)
            case .large: CGSize(width: 64, height: 32)
            }
        }

        var font: Font {
            switch self {
            case .small: .system(size: 11)
            case .regular: .system(size: 12.5)
            case .large: .system(size: 13)
            }
        }
    }

    let label: String?
    let size: Size
    @Environment(\.wispMotion) private var motion

    public init(_ label: String? = "Thinking", size: Size = .regular) {
        self.label = label
        self.size = size
    }

    public var body: some View {
        let moving = motion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { context in
            let time = moving ? context.date.timeIntervalSinceReferenceDate * speed : 0.35
            let layout = size == .large
                ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: size == .small ? 6 : 8))
            layout {
                WispGusts(time: time)
                    .frame(width: size.lines.width, height: size.lines.height)
                if let label {
                    Text(label)
                        .font(size.font)
                        .foregroundStyle(shimmer(phase: moving ? (time * 0.55).truncatingRemainder(dividingBy: 1) : 0.5))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? "Thinking")
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// Calm drifts, Snappy hurries.
    private var speed: Double {
        switch motion {
        case .calm: 0.7
        case .snappy: 1.3
        default: 1
        }
    }

    /// Secondary text with a brighter band passing from left to right (a little past each edge, so it fully
    /// leaves before coming back).
    private func shimmer(phase: Double) -> LinearGradient {
        let center = phase * 1.6 - 0.3
        let dim = Color.secondary.opacity(0.75)
        func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }
        return LinearGradient(stops: [
            .init(color: dim, location: 0),
            .init(color: dim, location: clamp(center - 0.22)),
            .init(color: .primary, location: clamp(center)),
            .init(color: dim, location: clamp(center + 0.22)),
            .init(color: dim, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }
}

/// Three wind lines, faint, with a short bright gust running along each, one after another.
struct WispGusts: View {
    let time: Double

    var body: some View {
        Canvas { context, canvasSize in
            let rect = CGRect(origin: .zero, size: canvasSize)
            let width = max(1, canvasSize.height / 9)
            for index in 0..<3 {
                let path = line(index, in: rect)
                context.stroke(path, with: .color(.primary.opacity(0.13)),
                               style: StrokeStyle(lineWidth: width, lineCap: .round))
                // The gust: a segment that blows in from the left and out to the right, each line a beat apart.
                let progress = (time * 0.9 + Double(index) * 0.27).truncatingRemainder(dividingBy: 1)
                let head = progress * 1.5
                let tail = head - 0.45
                guard head > 0, tail < 1 else { continue }
                let gust = path.trimmedPath(from: max(0, tail), to: min(1, head))
                // Fades in as it arrives and out as it leaves.
                let strength = sin(progress * .pi)
                context.stroke(gust, with: .style(.tint.opacity(0.35 + 0.65 * strength)),
                               style: StrokeStyle(lineWidth: width * 1.15, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }

    /// The motif's curve (`WispStreamlinesShape`), three lines stacked and shifted so they read as moving air.
    private func line(_ index: Int, in rect: CGRect) -> Path {
        let t = CGFloat(index) / 2
        let inset = rect.width * (index == 1 ? 0 : 0.14)
        let y = rect.minY + rect.height * (0.18 + t * 0.64)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + inset * (index == 2 ? 1.6 : 1), y: y + rect.height * 0.08))
        path.addCurve(to: CGPoint(x: rect.maxX - inset * (index == 0 ? 0.4 : 1), y: y - rect.height * 0.1),
                      control1: CGPoint(x: rect.minX + rect.width * 0.38, y: y - rect.height * 0.22),
                      control2: CGPoint(x: rect.minX + rect.width * 0.62, y: y + rect.height * 0.16))
        return path
    }
}
