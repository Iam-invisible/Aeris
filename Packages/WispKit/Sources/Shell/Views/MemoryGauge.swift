import BrowserCore
import DesignSystem
import SwiftUI

/// The memory budget's gauge at the bottom of the sidebar: a hairline that fills as Wisp nears its budget.
/// Quiet on purpose: gray while there's room, darker when near, and only says numbers on hover.
/// Shown only while a budget is set; a click opens Settings ▸ Speed & Memory.
struct MemoryGauge: View {
    let performance: PerformanceState
    let open: () -> Void
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispSage) private var sage

    var body: some View {
        let level = performance.gaugeLevel
        Button(action: open) {
            VStack(alignment: .leading, spacing: 5) {
                if hovering {
                    HStack {
                        Text("Memory")
                        Spacer()
                        Text(performance.gaugeText).monospacedDigit()
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.07))
                        Capsule()
                            .fill(fill(level))
                            .frame(width: max(3, proxy.size.width * performance.gaugeFraction))
                    }
                }
                .frame(height: 3)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in withMotion(motion) { hovering = over } }
        .wispHelp(help(level))
        .accessibilityLabel("Memory")
        .accessibilityValue(performance.gaugeText)
    }

    private func fill(_ level: MemoryGaugeLevel) -> Color {
        switch level {
        case .comfortable: sage ? WispSage.accent.opacity(0.6) : Color.primary.opacity(0.28)
        case .near: sage ? WispSage.accent : Color.primary.opacity(0.55)
        case .over: Color.orange.opacity(0.8)
        }
    }

    private func help(_ level: MemoryGaugeLevel) -> String {
        switch level {
        case .comfortable: "\(performance.gaugeText). Click to change the budget."
        case .near: "\(performance.gaugeText). The tabs you used longest ago will sleep soon."
        case .over: "\(performance.gaugeText). Putting old tabs to sleep."
        }
    }
}
