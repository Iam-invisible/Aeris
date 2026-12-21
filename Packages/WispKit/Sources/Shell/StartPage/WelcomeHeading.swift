import BrowserCore
import DesignSystem
import SwiftUI

/// Keep clock updates local to the heading. Private windows identify themselves in place of the greeting.
struct WelcomeHeading: View {
    let isPrivate: Bool
    let compact: Bool

    var body: some View {
        if isPrivate {
            VStack(spacing: 8) {
                Image(systemName: "eyeglasses").font(.system(size: 28))
                Text("Private window").wispTitleFont(30)
                Text("Pages you visit here aren't saved to history.")
                    .font(.system(size: 14)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
        } else {
            TimelineView(.everyMinute) { context in
                let date = context.date
                VStack(spacing: compact ? 6 : 11) {
                    HStack(spacing: 9) {
                        WispMark(size: 21, style: .glyph)
                        Text(date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                        Circle().frame(width: 3, height: 3).opacity(0.6)
                        Text(date.formatted(date: .omitted, time: .shortened)).monospacedDigit()
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.66))
                    Text(StartGreeting.text(hour: Calendar.current.component(.hour, from: date)) + ".")
                        .font(.system(size: compact ? 37 : 52, weight: .regular))
                        .tracking(compact ? -1.4 : -2.1)
                        .foregroundStyle(.primary.opacity(0.93))
                }
                .lineLimit(1).minimumScaleFactor(0.73)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// One quiet line for Sage's existing window counts. Details stay available on hover and to VoiceOver.
struct WindowSummary: View {
    let model: BrowserWindowModel

    var body: some View {
        let tabs = model.allTabs
        let blocked = tabs.reduce(0) { $0 + $1.blockedCount }
        let asleep = tabs.filter(\.isSleeping).count
        let awake = tabs.count - asleep
        let memory = model.performance?.memoryUsed ?? 0
        let usage = memory > 0 ? " · " + ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory) + " in use" : ""
        HStack(spacing: 14) {
            Label(blocked == 1 ? "1 tracker blocked" : "\(blocked.formatted()) trackers blocked", systemImage: "shield.lefthalf.filled")
            Rectangle().frame(width: 1, height: 12).opacity(0.28)
            Label(awake == 1 ? "1 tab awake" : "\(awake) tabs awake", systemImage: "square.on.square")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.primary.opacity(0.64))
        .lineLimit(1).minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(asleep) asleep" + usage)
        .wispHelp("\(tabs.count) open · \(asleep) asleep" + usage)
    }
}
