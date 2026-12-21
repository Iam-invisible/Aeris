import BrowserCore
import DesignSystem
import SwiftUI

/// The running study session in the sidebar: a ring with the time left ("Studying · 18:42"), and the gentle
/// notice when a block or break ends. Click it for pause, skip and end. Only there while a session runs.
struct StudySessionIndicator: View {
    let model: BrowserWindowModel
    @State private var showsControls = false
    @State private var hovering = false

    var body: some View {
        if model.isEnabled(.studySessions), let tools = model.powerTools?.studyIfLoaded, let session = tools.session {
            Button { showsControls.toggle() } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            HStack(spacing: 8) {
                                StudyRing(progress: session.progress(at: context.date), phase: session.phase)
                                Text(session.label(at: context.date))
                                    .font(.system(size: 12, weight: .medium))
                                    .monospacedDigit()
                            }
                        }
                        Spacer(minLength: 0)
                        if session.phase == .ready {
                            Button("Start") { tools.startNextBlock() }
                                .buttonStyle(.wispText)
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    if let notice = tools.notice {
                        Text(notice.title).font(.system(size: 12, weight: .semibold))
                        Text(notice.body).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(hovering || showsControls ? 0.08 : 0.045)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .wispPopover(isPresented: $showsControls, placement: .above) {
                StudySessionControls(model: model, tools: tools) { showsControls = false }
            }
            .accessibilityLabel("Study session")
            .padding(.bottom, 6)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

/// The compact bar's version: just the ring, with the same controls.
struct StudySessionButton: View {
    let model: BrowserWindowModel
    @State private var showsControls = false

    var body: some View {
        if model.isEnabled(.studySessions), let tools = model.powerTools?.studyIfLoaded, let session = tools.session {
            Button { showsControls.toggle() } label: {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    StudyRing(progress: session.progress(at: context.date), phase: session.phase, size: 18)
                        .frame(width: 28, height: 28)
                        .wispHelp(session.label(at: context.date))
                }
                .overlay(alignment: .topTrailing) {
                    if tools.notice != nil { Circle().fill(.tint).frame(width: 6, height: 6) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Study session")
            .wispPopover(isPresented: $showsControls) {
                StudySessionControls(model: model, tools: tools) { showsControls = false }
            }
        }
    }
}

/// A small progress ring: the tint while studying, soft green on a break, empty while waiting.
struct StudyRing: View {
    let progress: Double
    let phase: StudyPhase
    var size: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.14), lineWidth: 2)
            Circle()
                .trim(from: 0, to: phase == .ready ? 0 : progress)
                .stroke(phase == .rest ? AnyShapeStyle(Color.green.opacity(0.8)) : AnyShapeStyle(.tint),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Pause, skip and end, the lengths, and this week's study time.
struct StudySessionControls: View {
    let model: BrowserWindowModel
    let tools: StudyTools
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let session = tools.session {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HStack(spacing: 10) {
                        StudyRing(progress: session.progress(at: context.date), phase: session.phase, size: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.label(at: context.date)).font(.system(size: 14, weight: .semibold)).monospacedDigit()
                            Text(session.completedBlocks == 1 ? "1 block done" : "\(session.completedBlocks) blocks done")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let notice = tools.notice {
                    Text(notice.body).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 14) {
                    if session.phase == .ready {
                        Button("Start next block") { tools.startNextBlock() }
                    } else if session.isPaused {
                        Button("Resume") { tools.resume() }
                    } else {
                        Button("Pause") { tools.pause() }
                    }
                    if session.phase != .ready {
                        Button(session.phase == .work ? "Take a break" : "Skip break") { tools.skip() }
                    }
                    Button("End") {
                        tools.end()
                        close()
                    }
                }
                .buttonStyle(.wispText)
                .font(.system(size: 12.5))
                Text("\(tools.settings.settings.study.plan.workMinutes) min work, \(tools.settings.settings.study.plan.breakMinutes) min breaks. Change them in Settings ▸ Tools.")
                    .font(.caption2).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            WispDivider()
            TimelineView(.periodic(from: .now, by: 30)) { context in
                StudyWeekChart(week: tools.logIncludingNow(at: context.date).week(containing: context.date))
            }
        }
        .padding(14)
        .frame(width: 270, alignment: .leading)
    }
}

/// This week's study, one bar a day, with the total and how it compares with last week.
struct StudyWeekChart: View {
    let week: StudyWeek

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This week").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            let most = max(week.days.map(\.seconds).max() ?? 0, 3600)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(week.days) { day in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(day.seconds > 0 ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.1)))
                            .frame(height: max(3, 44 * day.seconds / most))
                            .opacity(day.isFuture ? 0.4 : 1)
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .wispHelp("\(day.date.formatted(.dateTime.weekday(.wide))): \(StudyDuration.text(day.seconds))")
                }
            }
            .frame(height: 60, alignment: .bottom)
            Text(week.summary).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if week.streak > 1 {
                Text("\(week.streak) days in a row.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
