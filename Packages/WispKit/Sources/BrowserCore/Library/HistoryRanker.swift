import Foundation

/// Orders history matches the way people expect: pages you visit often, recently, or typed yourself come
/// first, and pages whose domain starts with what you typed beat pages that only mention it.
public enum HistoryRanker {
    public static func score(_ entry: HistoryEntry, query: String, now: Date) -> Double {
        let days = max(0, now.timeIntervalSince(entry.lastVisit) / 86_400)
        let recency: Double = switch days {
        case ..<4: 100
        case ..<14: 70
        case ..<31: 50
        case ..<90: 30
        default: 10
        }
        var score = recency * Double(entry.visitCount + 2 * entry.typedCount + 1)

        let q = query.lowercased().trimmingCharacters(in: .whitespaces)
        let host = LibraryDatabase.host(of: entry.url)
        if !q.isEmpty {
            if host.hasPrefix(q) {
                score *= 4
                // The site's front page beats deep links when you're typing a domain.
                if entry.url.path().count <= 1 { score *= 1.5 }
            } else if entry.title.lowercased().hasPrefix(q) {
                score *= 1.5
            }
        }
        return score
    }

    public static func rank(_ entries: [HistoryEntry], query: String, now: Date, limit: Int) -> [HistoryEntry] {
        Array(entries.map { ($0, score($0, query: query, now: now)) }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map(\.0))
    }
}

/// Inline completion: typing "git" in the command bar fills in "hub.com" (selected, so typing over it
/// replaces it), like Safari and Chrome.
public enum InlineAutocomplete {
    /// - Parameter candidates: best-ranked history first.
    /// - Returns: the text to append to `typed`, or nil.
    public static func completion(for typed: String, candidates: [HistoryEntry]) -> String? {
        let lowered = typed.lowercased()
        guard !lowered.isEmpty, !lowered.contains(where: \.isWhitespace) else { return nil }
        // Allow the user to type "www." or a scheme and still get completions.
        let prefixes = ["https://www.", "http://www.", "https://", "http://", "www."]
        let stripped = prefixes.first { lowered.hasPrefix($0) }.map { String(lowered.dropFirst($0.count)) } ?? lowered
        guard !stripped.isEmpty else { return nil }
        let typedHasPath = stripped.contains("/")

        for entry in candidates {
            let host = LibraryDatabase.host(of: entry.url)
            let target: String
            if typedHasPath {
                var path = entry.url.path()
                if let query = entry.url.query() { path += "?" + query }
                target = host + path
            } else {
                target = host
            }
            if target.hasPrefix(stripped), target.count > stripped.count {
                // The user's own text (casing, "www.", scheme) is kept; only the rest is appended.
                return String(target.dropFirst(stripped.count))
            }
        }
        return nil
    }
}
