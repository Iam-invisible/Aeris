import BrowserCore
import DesignSystem
import SwiftUI

/// Sage's start page panels: what Shields blocked on this window's tabs, and how many of them are awake.
///
/// Why: the Sage design (docs/design) puts two gradient panels with big figures under the search field, so the
/// new tab says something useful at a glance. Real numbers only: both come from the tabs already in memory, read
/// when the page draws, so they cost nothing to keep. Shown in Sage Spaces only; other colors keep the plain page.
struct StartPageGlance: View {
    let model: BrowserWindowModel
    let width: CGFloat

    var body: some View {
        let tabs = model.allTabs
        let blocked = tabs.reduce(0) { $0 + $1.blockedCount }
        let asleep = tabs.filter(\.isSleeping).count
        let awake = tabs.count - asleep
        let memory = model.performance?.memoryUsed ?? 0
        HStack(alignment: .top, spacing: 8) {
            GlancePanel(title: "Blocked in this window",
                        figure: blocked.formatted(), tail: blocked == 1 ? " tracker" : " trackers",
                        note: tabsNote(tabs.count))
            GlancePanel(title: "Tabs in this window",
                        figure: "\(awake)", tail: " awake",
                        note: memoryNote(asleep: asleep, memory: memory))
        }
        .frame(width: width)
    }

    private func tabsNote(_ count: Int) -> String {
        switch count {
        case 0: "Open a site to start"
        case 1: "Across 1 open tab"
        default: "Across \(count) open tabs"
        }
    }

    private func memoryNote(asleep: Int, memory: UInt64) -> String {
        let sleeping = asleep == 0 ? "None asleep" : "\(asleep) asleep"
        guard memory > 0 else { return sleeping }
        return sleeping + " · " + ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory) + " in use"
    }
}

/// One panel: a small title, a big figure with a sage tail, and a quiet line under it.
private struct GlancePanel: View {
    let title: String
    let figure: String
    let tail: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .medium))
            WispFigure(figure, tail: tail, size: 30)
            Text(note).font(.system(size: 11)).opacity(0.7)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wispSagePanel()
        .accessibilityElement(children: .combine)
    }
}

/// Sage's start page heading: the date and time on a quiet line, then the greeting, big and tightly tracked.
struct SageStartHeader: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 10) {
                Text("\(context.date.formatted(.dateTime.weekday(.wide).day().month(.wide))) · \(context.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(StartGreeting.text(hour: Calendar.current.component(.hour, from: context.date)) + ".")
                    .font(.system(size: 44, weight: .regular))
                    .tracking(-1.8)
                    .foregroundStyle(.primary.opacity(0.92))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
