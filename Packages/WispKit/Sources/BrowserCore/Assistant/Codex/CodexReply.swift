import Foundation

/// Short recovery steps without putting command output or account details into the conversation.
public enum CodexFailure: Error, Equatable, Sendable {
    case notInstalled, signedOut, limitReached, offline, other

    public var message: String {
        switch self {
        case .notInstalled: "ChatGPT needs the Codex CLI. Install it, then run “codex login” in Terminal and choose ChatGPT."
        case .signedOut: "Run “codex login” in Terminal and sign in with ChatGPT, then ask again."
        case .limitReached: "You've reached your Codex usage limit. Try again later."
        case .offline: "Couldn't reach ChatGPT. Check your connection and try again."
        case .other: "ChatGPT couldn't answer. Check that the Codex CLI is up to date and try again."
        }
    }

    static func from(_ message: String) -> Self {
        let text = message.lowercased()
        if ["401", "unauthorized", "sign in", "login", "authentication", "refresh token"].contains(where: text.contains) {
            return .signedOut
        }
        if ["429", "rate limit", "usage limit", "usage_limit", "quota"].contains(where: text.contains) {
            return .limitReached
        }
        if ["connect", "network", "timed out", "error sending request"].contains(where: text.contains) {
            return .offline
        }
        return .other
    }
}

/// Codex reports whole assistant messages, including progress updates. Only return the final answer of a successful turn.
public enum CodexReply {
    public static func answer(from output: Data, exitCode: Int32) throws -> String {
        var answer = ""
        var completed = false
        var failure: CodexFailure?
        for line in output.split(separator: 0x0A) {
            guard let event = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            switch event["type"] as? String {
            case "item.completed":
                guard let item = event["item"] as? [String: Any], item["type"] as? String == "agent_message",
                      item["phase"] as? String != "commentary", let text = item["text"] as? String else { continue }
                answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
            case "turn.completed":
                completed = true
            case "error", "turn.failed":
                let error = event["error"] as? [String: Any]
                let message = error?["message"] as? String ?? event["message"] as? String ?? ""
                failure = CodexFailure.from(message)
                if event["type"] as? String == "turn.failed" { throw failure ?? .other }
            default: continue
            }
        }
        guard exitCode == 0, completed, !answer.isEmpty else { throw failure ?? .other }
        return answer
    }
}
