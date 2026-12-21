import Foundation

/// The chat so far, as short plain lines the model can read: what the user asked, what the assistant said
/// and what it did in the browser. It exists because the on-device model's context is small: when a chat
/// outgrows it, a fresh model session starts from this recap instead of forgetting the chat, and the
/// action planner reads it to understand "them" or "that one".
public enum ConversationRecap {
    public struct Turn: Equatable, Sendable {
        public enum Role: Sendable { case user, assistant, action, memory }
        public var role: Role
        public var text: String

        public init(_ role: Role, _ text: String) {
            self.role = role
            self.text = text
        }
    }

    /// Longest any one turn gets in a recap, so one long answer doesn't crowd out the rest.
    public static let maxTurnCharacters = 400

    /// A plan in the chat as one line: each step, the tabs it touches and how it went ("Close 2 tabs (Lo-fi
    /// beats, A short) — done").
    public static func line(for run: ActionRun) -> String {
        run.plan.steps.map { step in
            let tabs = step.tabTitles.isEmpty ? "" : " (\(step.tabTitles.joined(separator: ", ")))"
            let status = switch run.outcomes[step.id] {
            case .done: run.phase == .undone ? "undone" : "done"
            case .failed: "didn't work"
            case .skipped: "skipped"
            case nil: run.phase == .proposed ? "waiting for the user to run it" : "not done"
            }
            return "\(step.title)\(tabs) — \(status)"
        }.joined(separator: "; ")
    }

    /// The newest turns that fit in `maxCharacters`, oldest first, one per line ("User: …"). Empty turns are
    /// skipped; a turn too long for what's left is cut, and older turns than that are dropped.
    public static func text(_ turns: [Turn], maxCharacters: Int) -> String {
        var lines: [String] = []
        var used = 0
        for turn in turns.reversed() {
            let body = AssistantPrompts.singleLine(turn.text)
            guard !body.isEmpty else { continue }
            let label = switch turn.role {
            case .user: "User: "
            case .assistant: "Assistant: "
            case .action: "Planned in the browser: "
            case .memory: "Remembered about the user: "
            }
            let room = maxCharacters - used - label.count - 1
            guard room >= 40 else { break }
            let line = label + AssistantPrompts.truncated(body, to: min(room, maxTurnCharacters))
            lines.append(line)
            used += line.count + 1
        }
        return lines.reversed().joined(separator: "\n")
    }
}
