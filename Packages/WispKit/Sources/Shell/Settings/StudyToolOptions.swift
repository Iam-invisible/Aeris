import BrowserCore
import DesignSystem
import SwiftUI

/// Lecture mode's options: the speed it remembers for each site.
struct LectureSpeedRows: View {
    let settings: SettingsStore

    var body: some View {
        let speeds = settings.settings.study.playbackSpeeds
        if speeds.isEmpty {
            Text("Speeds you pick on a site are remembered here.").font(.callout).foregroundStyle(.secondary)
        }
        ForEach(speeds.keys.sorted(), id: \.self) { site in
            LabeledContent(site) {
                HStack(spacing: 12) {
                    Text(PlaybackSpeed.label(speeds[site] ?? 1)).monospacedDigit().foregroundStyle(.secondary)
                    Button("Forget") {
                        settings.update { $0.study.playbackSpeeds[site] = nil }
                        LectureSpeeds.reinstall(settings.settings)
                    }
                    .buttonStyle(.wispLink)
                }
            }
        }
    }
}

/// Study sessions' options: block and break lengths, what happens in them, this week's study time and school hours.
struct StudySessionToolOptions: View {
    let settings: SettingsStore
    /// The running study tools, to apply new lengths to a session in progress.
    let studyTools: () -> StudyTools?

    var body: some View {
        WispMenuPicker("Work blocks", selection: planBinding(\.workMinutes), options: Array(StudyPlan.workChoices)) { "\($0) minutes" }
        WispMenuPicker("Breaks", selection: planBinding(\.breakMinutes), options: Array(StudyPlan.breakChoices)) { "\($0) minutes" }
        Toggle("Block distracting sites during work blocks", isOn: settings.binding(\.study.blocksSitesWhileStudying))
        Toggle("Notify me when a block or break ends", isOn: settings.binding(\.study.notifiesAtEnd))
        StudyWeekChart(week: (studyTools()?.logIncludingNow() ?? StudyTools.loadLog()).week(containing: .now))
            .padding(.vertical, 4)
        SchoolHoursRows(settings: settings)
    }

    private func planBinding(_ keyPath: WritableKeyPath<StudyPlan, Int>) -> Binding<Int> {
        Binding(get: { settings.settings.study.plan[keyPath: keyPath] }, set: { value in
            settings.update { $0.study.plan[keyPath: keyPath] = value }
            studyTools()?.planChanged(settings.settings.study.plan)
        })
    }
}

/// School hours: the days and times daily site limits apply, under Study sessions.
private struct SchoolHoursRows: View {
    let settings: SettingsStore

    var body: some View {
        let hours = settings.settings.study.schoolHours
        ToolOptionHeading("School hours", "With school hours on, daily site limits (under Focus mode) only count and block during these times. Hours past midnight belong to the day they start.")
        Toggle("Only limit sites during school hours", isOn: settings.binding(\.study.schoolHours.isOn))
        if hours.isOn {
            HStack(spacing: 4) {
                let symbols = Calendar.current.veryShortWeekdaySymbols
                let order = (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
                ForEach(order, id: \.self) { weekday in
                    let on = hours.days.contains(weekday)
                    Button(symbols.indices.contains(weekday - 1) ? symbols[weekday - 1] : "\(weekday)") {
                        settings.update { settings in
                            if on { settings.study.schoolHours.days.remove(weekday) } else { settings.study.schoolHours.days.insert(weekday) }
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(on ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(Color.primary.opacity(0.06))))
                    .accessibilityLabel(Calendar.current.weekdaySymbols[weekday - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            timePicker("Starts", \.start)
            timePicker("Ends", \.end)
            Text(hours.summary()).font(.callout).foregroundStyle(.secondary)
        }
    }

    /// A time of day in 15-minute steps (keeping an off-step time already set), as a Wisp menu.
    private func timePicker(_ title: String, _ keyPath: WritableKeyPath<SchoolHours, Int>) -> some View {
        let current = settings.settings.study.schoolHours[keyPath: keyPath]
        let options = Array(Set(stride(from: 0, to: 24 * 60, by: 15)).union([current])).sorted()
        return WispMenuPicker(title, selection: Binding(get: { current }, set: { minutes in
            settings.update { $0.study.schoolHours[keyPath: keyPath] = minutes }
        }), options: options) { minutes in
            let date = Calendar.current.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: .now) ?? .now
            return date.formatted(date: .omitted, time: .shortened)
        }
    }
}
