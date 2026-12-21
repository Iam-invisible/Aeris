import Foundation

/// What the assistant's orb is doing: resting in its corner, thinking, splitting off an answer or
/// taking one back, and whether its question field and its answer are out.
///
/// Why a value of its own: the steps come from several places (a click, the model finishing, a timer, the answer's
/// close button) and can overlap. Each step here is ignored unless it makes sense now, so a late timer can't bring
/// back an answer the user closed.
public struct OrbState: Equatable, Sendable {
    public enum Stage: Equatable, Sendable { case resting, working, dividing, absorbing }

    public private(set) var stage: Stage = .resting
    /// The question field is open beside the orb.
    public private(set) var isAsking = false
    /// The answer is out, formed from a piece of the orb.
    public private(set) var hasAnswer = false

    public init() {}

    /// The orb was clicked: the field opens, unless it's busy. An answer stays out, to follow up on.
    public mutating func openField() {
        guard stage == .resting else { return }
        isAsking = true
    }

    public mutating func closeField() { isAsking = false }

    /// Something was asked. The last answer goes back into the orb as it sets off.
    public mutating func startWork() {
        isAsking = false
        hasAnswer = false
        stage = .working
    }

    /// The work is done: a piece of the orb splits off if there's something to show, else it just settles.
    public mutating func finishWork(withAnswer: Bool) {
        guard stage == .working else { return }
        stage = withAnswer ? .dividing : .resting
    }

    /// The droplet landed and becomes the answer.
    public mutating func formAnswer() {
        guard stage == .dividing else { return }
        stage = .resting
        hasAnswer = true
    }

    /// The answer was closed: it turns back into a droplet, which the orb takes in.
    public mutating func dismissAnswer() {
        isAsking = false
        guard hasAnswer else { return }
        hasAnswer = false
        stage = .absorbing
    }

    public mutating func absorbed() {
        guard stage == .absorbing else { return }
        stage = .resting
    }

    /// Everything back in, at once (the assistant was turned off, or its chat moved to the side panel).
    public mutating func reset() { self = OrbState() }

    /// How the orb moves now. `isRunningPlan`: a plan the user approved is being carried out under an open answer.
    public func mood(isRunningPlan: Bool = false) -> OrbMood {
        switch stage {
        case .working: .working
        case .dividing: .dividing
        case .absorbing: .absorbing
        case .resting: isAsking ? .attentive : hasAnswer ? (isRunningPlan ? .working : .holding) : .idle
        }
    }
}

/// How the orb moves: each mood has its own place to be, size and liveliness (`OrbBody`).
public enum OrbMood: Equatable, Sendable {
    /// Drifting about its corner.
    case idle
    /// Holding still next to the question field.
    case attentive
    /// Thinking: it opens into three drops that swing round and melt back into one, over and over.
    case working
    /// A piece of it splits off and drops to where the answer goes.
    case dividing
    /// Smaller, since part of it is the answer.
    case holding
    /// The piece comes back.
    case absorbing
}
