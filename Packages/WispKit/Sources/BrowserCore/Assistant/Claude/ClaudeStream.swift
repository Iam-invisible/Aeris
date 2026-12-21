import Foundation

/// Why Claude didn't answer, in words that say what to do about it.
public enum ClaudeFailure: Error, Equatable, Sendable {
    case notInstalled
    case signedOut
    /// The plan's limit is used up; Claude Code's own sentence says when it resets.
    case limitReached(String)
    case declined
    case offline
    case other

    public var message: String {
        switch self {
        case .notInstalled: "Claude answers through Claude Code, which isn't on this Mac yet."
        case .signedOut: "Claude Code isn't signed in. Open Terminal, run “claude auth login”, then ask again."
        case .limitReached(let words): words.isEmpty ? "You've reached your Claude plan's limit for now. Try again later." : words
        case .declined: "Claude can't help with that."
        case .offline: "Couldn't reach Claude. Check your connection and try again."
        case .other: "Claude couldn't answer. If it keeps happening, run “claude update” in Terminal."
        }
    }
}

/// Reads Claude Code's streamed output (`--output-format stream-json`), one JSON object per line. It skips what it
/// doesn't know, so a newer Claude Code that adds messages keeps working.
public struct ClaudeStream: Sendable {
    /// The answer so far.
    public private(set) var text = ""
    /// Set once the run is over: the answer is complete, or why there's none.
    public private(set) var failure: ClaudeFailure?
    public private(set) var isFinished = false
    /// What went wrong according to the last message, for the result line that only repeats its words.
    private var reportedError: String?

    public init() {}

    /// Takes one line. True when `text` changed.
    @discardableResult
    public mutating func read(_ line: Data) -> Bool {
        guard !line.isEmpty, let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return false }
        switch object["type"] as? String {
        case "stream_event":
            guard let event = object["event"] as? [String: Any], event["type"] as? String == "content_block_delta",
                  let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                  let piece = delta["text"] as? String, !piece.isEmpty else { return false }
            text += piece
            return true
        case "assistant":
            if let error = object["error"] as? String { reportedError = error }
            return false
        case "result":
            return finish(object)
        default:
            return false
        }
    }

    private mutating func finish(_ result: [String: Any]) -> Bool {
        isFinished = true
        let words = (result["result"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if result["stop_reason"] as? String == "refusal" {
            failure = .declined
        } else if result["is_error"] as? Bool == true || result["subtype"] as? String != "success" {
            failure = Self.failure(reportedError, words: words)
        } else if !words.isEmpty, words != text {
            text = words // The whole answer, in case pieces were missed.
            return true
        }
        return false
    }

    private static func failure(_ error: String?, words: String) -> ClaudeFailure {
        switch error {
        case "authentication_failed", "oauth_org_not_allowed": return .signedOut
        case "rate_limit", "billing_error": return .limitReached(AssistantPrompts.truncated(AssistantPrompts.singleLine(words), to: 200))
        default: break
        }
        let words = words.lowercased()
        if words.contains("/login") || words.contains("authenticate") { return .signedOut }
        if words.contains("connect") || words.contains("network") { return .offline }
        return .other
    }
}
