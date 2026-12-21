import Foundation

/// Decides whether text typed to the assistant asks it to do something ("close all YouTube tabs", "click Add
/// to cart") rather than to answer a question, so the panel can plan actions instead of chatting. Plain rules,
/// no model call: the request has to start with a verb Wisp can act on.
public enum ActionDetection {
    static let politePrefixes = ["please ", "pls ", "can you ", "could you ", "would you ", "will you ",
                                 "i want you to ", "i'd like you to ", "go ahead and ", "now "]

    static let verbs: Set<String> = [
        "open", "close", "move", "pin", "unpin", "mute", "unmute", "split", "switch", "go", "navigate", "take",
        "search", "click", "press", "tap", "hit", "type", "fill", "enter", "put", "scroll", "jump", "archive",
        "reload", "refresh", "show", "bring", "select", "focus", "send", "submit", "check", "uncheck", "choose",
        "add", "find", "visit", "load", "back", "forward", "play", "listen", "watch",
    ]

    /// "show me" and "find out" usually start questions, not actions.
    static let questionStarts = ["show me how", "show me why", "show me what", "find out", "read me",
                                 "check if", "check whether", "go over", "take a look", "add up"]

    /// True for text whose first word (after "please", "can you"…) is a verb Wisp can act on.
    public static func isAction(_ text: String) -> Bool {
        var lowered = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lowered.isEmpty else { return false }
        var stripped = true
        while stripped {
            stripped = false
            for prefix in politePrefixes where lowered.hasPrefix(prefix) {
                lowered.removeFirst(prefix.count)
                stripped = true
            }
        }
        if questionStarts.contains(where: lowered.hasPrefix) { return false }
        let words = lowered.split(whereSeparator: { $0.isWhitespace }).map {
            $0.trimmingCharacters(in: .punctuationCharacters)
        }
        guard let first = words.first, words.count >= 2 || ["back", "forward", "reload", "refresh"].contains(first)
        else { return false }
        if lowered.contains("side by side") { return true }
        return verbs.contains(first)
    }

    /// "Try again", "yah do that again", "go ahead": asks for the last request to be done again, which only makes
    /// sense in a chat that has one.
    static let retryPhrases: Set<String> = [
        "try again", "again", "retry", "do it again", "do that again", "try that again", "try it again",
        "one more time", "do it", "do that", "go ahead", "run it", "run it again", "redo", "redo it", "do it now",
        "repeat that", "repeat it",
    ]
    static let retryFillers = ["yah", "yeah", "yea", "ya", "yes", "yep", "yup", "ok", "okay", "sure", "please", "pls",
                               "can you", "could you", "just", "now", "and", "then"]

    public static func isRetry(_ text: String) -> Bool {
        var words = PageControlMatcher.normalized(text).split(separator: " ").map(String.init)
        var trimmed = true
        while trimmed, !words.isEmpty {
            trimmed = false
            for filler in retryFillers {
                let parts = filler.split(separator: " ").map(String.init)
                if words.starts(with: parts), words.count > parts.count {
                    words.removeFirst(parts.count)
                    trimmed = true
                }
                if words.count > parts.count, Array(words.suffix(parts.count)) == parts {
                    words.removeLast(parts.count)
                    trimmed = true
                }
            }
        }
        return retryPhrases.contains(words.joined(separator: " "))
    }
}
