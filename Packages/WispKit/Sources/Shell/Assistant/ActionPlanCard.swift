import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// What the assistant is about to do (or did) for a request, in the chat: the steps in plain words with the
/// tabs they touch, then Run and Cancel. A step that submits, buys, sends or deletes stops the run and asks
/// with a button that names it, so nothing like that ever happens on a single Run. Undo appears when done.
struct ActionPlanCard: View {
    let model: BrowserWindowModel
    let messageID: UUID
    let run: ActionRun

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            VStack(alignment: .leading, spacing: 8) {
                ForEach(run.plan.steps) { step in
                    StepRow(step: step, status: status(of: step))
                }
            }
            ForEach(run.plan.visibleNotes + run.failures, id: \.self) { note in
                Label(note, systemImage: "info.circle")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            footer
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .animation(model.motion.animation, value: run)
    }

    private var header: some View {
        HStack(spacing: 6) {
            WispIconView(.spark, size: 13).foregroundStyle(.tint)
            Text(headline).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 0)
        }
    }

    private var headline: String {
        switch run.phase {
        case .proposed: run.plan.steps.count == 1 ? "Here's the plan" : "Here's the plan, \(run.plan.steps.count) steps"
        case .running: "Working on it"
        case .needsConfirm: "Check this first"
        case .finished: run.failures.isEmpty ? "Done" : "Done, with a problem"
        case .cancelled: "Cancelled"
        case .undone: "Undone"
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch run.phase {
        case .proposed:
            HStack(spacing: 8) {
                Button(run.plan.needsConfirmation ? "Start" : "Run") { model.runPlan(messageID) }
                    .buttonStyle(PlanButtonStyle(prominent: true))
                Button("Cancel") { model.stopPlan(messageID) }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
            }
            if run.plan.needsConfirmation {
                Text("You'll be asked again before anything that can't be undone.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        case .running:
            HStack {
                WispThinking("Working")
                Spacer()
                Button("Stop") { model.stopPlan(messageID) }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
            }
        case .needsConfirm:
            if let step = run.stepAwaitingConfirm {
                VStack(alignment: .leading, spacing: 8) {
                    Text(confirmText(for: step))
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button(step.title) { model.confirmPlanStep(messageID) }
                            .buttonStyle(PlanButtonStyle(prominent: true))
                        Button("Stop here") { model.stopPlan(messageID) }
                            .buttonStyle(.wispText)
                            .font(.system(size: 12))
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.orange.opacity(0.1)))
            }
        case .finished:
            if run.canUndo {
                Button("Undo") { model.undoPlan(messageID) }
                    .buttonStyle(.wispPill)
            }
        case .cancelled, .undone:
            EmptyView()
        }
    }

    private func confirmText(for step: ActionStep) -> String {
        let site = model.selectedTab?.url?.host().map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
        let place = site.map { " on \($0)" } ?? ""
        switch step.action {
        case .fill: return "This sends what's typed\(place), and it can't be undone."
        default: return "This might buy, send, submit or delete something\(place), and it can't be undone."
        }
    }

    private func status(of step: ActionStep) -> StepRow.Status {
        switch run.outcomes[step.id] {
        case .done: return .done
        case .failed: return .failed
        case .skipped: return .skipped
        case nil:
            if case .needsConfirm(let id) = run.phase, id == step.id { return .waiting }
            return .pending
        }
    }
}

private struct StepRow: View {
    enum Status { case pending, waiting, done, failed, skipped }

    let step: ActionStep
    let status: Status

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            icon
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(step.title)
                        .font(.system(size: 12.5))
                        .strikethrough(status == .skipped, color: .secondary)
                        .foregroundStyle(status == .skipped ? .secondary : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if step.risk == .confirm, status == .pending || status == .waiting {
                        Text("Asks first")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.orange.opacity(0.12)))
                    }
                }
                if !step.tabTitles.isEmpty { chips }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var icon: some View {
        switch status {
        case .pending: Image(systemName: "circle").foregroundStyle(.tertiary)
        case .waiting: Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
        case .failed: Image(systemName: "xmark.circle").foregroundStyle(.secondary)
        case .skipped: Image(systemName: "minus.circle").foregroundStyle(.tertiary)
        }
    }

    /// The tabs a step touches, as small chips (at most four, then "+2").
    private var chips: some View {
        let shown = step.tabTitles.prefix(4)
        let more = step.tabTitles.count - shown.count
        return WispFlowLayout(spacing: 4) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, title in
                chip(title)
            }
            if more > 0 { chip("+\(more)") }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: 150, alignment: .leading)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(Color.primary.opacity(0.07)))
            .foregroundStyle(.secondary)
    }

    private var accessibilityText: String {
        let state = switch status {
        case .pending: ""
        case .waiting: ", waiting for you"
        case .done: ", done"
        case .failed: ", didn't work"
        case .skipped: ", skipped"
        }
        return step.title + state
    }
}

/// The plan's buttons: a capsule in the Space's tint for the main one, a soft one otherwise.
private struct PlanButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, prominent: prominent)
    }

    private struct Label: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(Color.primary))
                .background(Capsule().fill(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.08))))
                .brightness(hovering ? 0.05 : 0)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}
