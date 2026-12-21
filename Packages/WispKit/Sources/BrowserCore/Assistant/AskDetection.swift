import Foundation

/// Decides whether command-bar text reads like a question for the assistant, so the command bar can offer
/// an "Ask" row without getting in the way of addresses and ordinary searches.
public enum AskDetection {
    private static let questionWords: Set<String> = [
        "what", "why", "how", "who", "when", "where", "which", "is", "are", "can", "could", "should",
        "would", "does", "do", "explain", "summarize", "compare",
    ]

    /// True for text that isn't an address, has at least 3 words, and ends with "?" or starts with a
    /// question word (what, why, how, …, explain, summarize, compare).
    public static func isQuestion(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resolved = URLInputResolver.resolve(trimmed), case .search = resolved else { return false }
        let words = trimmed.split(whereSeparator: \.isWhitespace)
        guard words.count >= 3, let first = words.first else { return false }
        if trimmed.hasSuffix("?") || trimmed.hasSuffix("？") { return true }
        let firstWord = first.lowercased().trimmingCharacters(in: .punctuationCharacters)
        return questionWords.contains(firstWord)
    }
}
