import BrowserCore
import DesignSystem
import SwiftUI

/// Activity Monitor's live series is discarded on close. The slower session series is explicitly opt-in.
struct PerformanceDashboard: View {
    let model: ActivityMonitorModel
    @State private var session = false
    @State private var metric = Metric.memory
    @State private var fraction: Double?

    private enum Metric: String, CaseIterable {
        case memory = "Memory", sleeping = "Sleeping", background = "Background"
        func value(_ sample: PerformanceHistory.Sample) -> Double {
            switch self {
            case .memory: Double(sample.bytes)
            case .sleeping: Double(sample.sleeping)
            case .background: Double(sample.background)
            }
        }
        func label(_ sample: PerformanceHistory.Sample) -> String {
            switch self {
            case .memory: ActivityFormat.memory(sample.bytes)
            case .sleeping: "\(sample.sleeping) asleep"
            case .background: "\(sample.background) awake in background"
            }
        }
    }

    var body: some View {
        let history = model.performance.keepsHistory && session ? model.performance.history : model.live
        let points = history.samples
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Performance").wispTitleFont(17)
                Spacer()
                if model.performance.keepsHistory {
                    Picker("Time range", selection: $session) {
                        Text("Live").tag(false)
                        Text("Session").tag(true)
                    }.labelsHidden().fixedSize()
                } else {
                    Text("Live · every 2 seconds").font(.caption).foregroundStyle(.secondary)
                }
            }
            WispCard {
                VStack(alignment: .leading, spacing: 9) {
                    WispSegmentedPicker(selection: $metric, options: Metric.allCases) { $0.rawValue }
                        .accessibilityLabel("Performance metric")
                    if let last = points.last {
                        let index = Int((Double(points.count - 1) * (fraction ?? 1)).rounded())
                        let selected = points[index]
                        HStack {
                            Text(metric.label(selected)).font(.headline)
                            Spacer()
                            Text(selected.date.formatted(.dateTime.hour().minute().second())).font(.caption).foregroundStyle(.secondary)
                        }.monospacedDigit()
                        chart(points)
                        Text("\(ActivityFormat.memory(last.bytes)) total · \(last.sleeping) asleep · \(last.background) awake in background")
                            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                    } else { Text("Waiting for the first sample…").foregroundStyle(.secondary) }
                    if let change = model.sleepChange {
                        Text(change).font(.callout.weight(.medium)).textSelection(.enabled)
                            .wispHelp("Total memory before and two seconds after the sleep request. Other activity also affects this number.")
                    }
                }.padding(13)
            }
            Text("Lightning indicates estimated energy impact from three CPU readings. Orange means at least 20% of one core. Tabs sharing a process share its rating.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chart(_ points: [PerformanceHistory.Sample]) -> some View {
        let values = points.map(metric.value)
        let maximum = max(1, values.max() ?? 0)
        return GeometryReader { proxy in
            Canvas { context, size in
                for i in 0...2 {
                    let y = 4 + (size.height - 8) * Double(i) / 2
                    var rule = Path()
                    rule.move(to: CGPoint(x: 0, y: y))
                    rule.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(rule, with: .color(.secondary.opacity(0.16)))
                }
                var line = Path()
                for (i, value) in values.enumerated() {
                    let point = CGPoint(x: 4 + max(0, size.width - 8) * Double(i) / Double(max(1, values.count - 1)),
                                        y: size.height - 4 - (size.height - 8) * value / maximum)
                    if i == 0 { line.move(to: point) } else { line.addLine(to: point) }
                    if i == Int((Double(values.count - 1) * (fraction ?? 1)).rounded()) {
                        context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)),
                                     with: .color(.accentColor))
                    }
                }
                context.stroke(line, with: .color(.accentColor), lineWidth: 2)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase { fraction = min(1, max(0, point.x / max(1, proxy.size.width))) }
                else { fraction = nil }
            }
        }.frame(height: 74).accessibilityLabel("\(metric.rawValue) over \(points.count) samples")
    }
}
