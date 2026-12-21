import Foundation

/// How to put back what a step changed. Recorded while a plan runs, applied in reverse by Undo.
public enum ActionUndo: Equatable, Sendable {
    /// A closed tab: open its address again in its Space, where it was in the list.
    case reopen(url: URL, title: String, spaceID: UUID, pinned: Bool, index: Int)
    /// A moved tab: back to the Space it came from, where it was in the list.
    case moveBack(tabID: UUID, spaceID: UUID, index: Int)
    case setPinned([UUID], Bool)
    case setMuted([UUID], Bool)
}

/// How one step went.
public enum ActionOutcome: Equatable, Sendable {
    case done
    case failed(String)
    case skipped
}

/// One plan on its way from proposed to done: which step is next, where it waits for a confirm, how each step
/// went and what Undo would put back. The window does the steps; this decides the order and the pauses.
public struct ActionRun: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// Shown, waiting for Run (or Cancel).
        case proposed
        case running
        /// Stopped before a step that submits, buys, sends or deletes, until the user confirms it.
        case needsConfirm(UUID)
        case finished
        case cancelled
        case undone
    }

    public private(set) var plan: ActionPlan
    public private(set) var phase: Phase = .proposed
    public private(set) var outcomes: [UUID: ActionOutcome] = [:]
    public private(set) var undo: [ActionUndo] = []
    private var nextIndex = 0
    private var confirmed: UUID?

    public init(plan: ActionPlan) {
        self.plan = plan
    }

    /// Run was chosen (or automatic mode started it).
    public mutating func start() {
        guard phase == .proposed else { return }
        phase = .running
    }

    /// The user confirmed the step it stopped at.
    public mutating func confirm() {
        guard case .needsConfirm(let id) = phase else { return }
        confirmed = id
        phase = .running
    }

    /// The next step to do, or nil when it's finished or waiting for a confirm (the phase says which).
    public mutating func next() -> ActionStep? {
        guard phase == .running else { return nil }
        guard nextIndex < plan.steps.count else {
            phase = .finished
            return nil
        }
        let step = plan.steps[nextIndex]
        if step.risk == .confirm, confirmed != step.id {
            phase = .needsConfirm(step.id)
            return nil
        }
        nextIndex += 1
        return step
    }

    /// How a step went, and how to put it back. A page step that failed skips the page steps after it,
    /// because they were planned for the page as it was.
    public mutating func record(_ step: ActionStep, _ outcome: ActionOutcome, undo records: [ActionUndo] = []) {
        outcomes[step.id] = outcome
        undo += records
        guard step.action.isPageAction, case .failed = outcome else { return }
        while nextIndex < plan.steps.count, plan.steps[nextIndex].action.isPageAction {
            outcomes[plan.steps[nextIndex].id] = .skipped
            nextIndex += 1
        }
    }

    /// Cancel or Stop: steps not done yet are skipped.
    public mutating func cancel() {
        guard [.proposed, .running].contains(phase) || isWaitingForConfirm else { return }
        for step in plan.steps where outcomes[step.id] == nil { outcomes[step.id] = .skipped }
        phase = outcomes.values.contains(.done) ? .finished : .cancelled
    }

    /// Undo was chosen: the records to apply, newest first.
    public mutating func takeUndo() -> [ActionUndo] {
        guard phase == .finished, !undo.isEmpty else { return [] }
        let records = Array(undo.reversed())
        undo = []
        phase = .undone
        return records
    }

    public var isWaitingForConfirm: Bool {
        if case .needsConfirm = phase { return true }
        return false
    }

    /// The step waiting for a confirm.
    public var stepAwaitingConfirm: ActionStep? {
        guard case .needsConfirm(let id) = phase else { return nil }
        return plan.steps.first { $0.id == id }
    }

    public var canUndo: Bool { phase == .finished && !undo.isEmpty }

    /// Problems to show after running ("The page changed, so that wasn't clicked").
    public var failures: [String] {
        plan.steps.compactMap { step in
            if case .failed(let message) = outcomes[step.id] { return message }
            return nil
        }
    }
}
