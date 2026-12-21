import BrowserCore
import SwiftUI

/// Aeris’s Soar wing. Large brand moments can play a short wingbeat on entry.
public struct WispMark: View {
    public enum Style: Sendable {
        case badge
        case glyph
    }

    let size: CGFloat
    let style: Style
    let drawsIn: Bool
    @Environment(\.wispMotion) private var motion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0.0

    public init(size: CGFloat, style: Style = .badge, drawsIn: Bool = false) {
        self.size = size
        self.style = style
        self.drawsIn = drawsIn
    }

    public var body: some View {
        let enabled = drawsIn && !reduceMotion && motion.allowsAmbientMotion
        SoarArtwork(phase: enabled ? phase : 0, badge: style == .badge, size: size)
            .accessibilityHidden(true)
            .task(id: enabled) {
                guard enabled, phase == 0 else { return }
                // Give the entrance transition a moment before the first upstroke.
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                withMotion(motion, timeline: 1.35) { phase = 1 }
            }
    }
}

/// The wing and name form a single accessible heading on new tabs.
public struct WispWordmark: View {
    let size: CGFloat

    public init(size: CGFloat) { self.size = size }

    public var body: some View {
        HStack(spacing: size * 0.3) {
            WispMark(size: size * 1.25, drawsIn: true)
            Text(Brand.name).wispDisplayFont(size)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Brand.name)
    }
}
