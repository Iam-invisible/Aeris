import Foundation

/// Finds a bang in command-bar text ("!yt cats", "cats !yt") and suggests bangs while one is being typed.
/// Only known bangs count: an unknown "!zzz" is ordinary search text, so nothing is ever sent to a bang service.
public enum BangParser {
    /// A known bang found in the text, and what's left to search for.
    public struct Match: Equatable, Sendable {
        public let bang: Bang
        /// The text with the bang token removed and whitespace collapsed. Empty means "open the site".
        public let query: String

        public init(bang: Bang, query: String) {
            self.bang = bang
            self.query = query
        }

        /// Where the match leads: the search URL, or the site's home page for an empty query.
        public var url: URL? { bang.url(for: query) }
    }

    /// The first whitespace-separated "!trigger" token that names a known bang (custom or built-in).
    public static func match(_ text: String, custom: [Bang]) -> Match? {
        let tokens = text.split(whereSeparator: \.isWhitespace)
        for (index, token) in tokens.enumerated() where token.count > 1 && token.hasPrefix("!") {
            guard let bang = BangCatalog.bang(for: String(token.dropFirst()), custom: custom) else { continue }
            var rest = tokens
            rest.remove(at: index)
            return Match(bang: bang, query: rest.joined(separator: " "))
        }
        return nil
    }

    /// Bangs whose trigger starts with what's typed, while the text is a lone "!prefix" token.
    /// Exact match first, then shorter triggers, then alphabetical.
    public static func completions(for text: String, custom: [Bang], limit: Int = 6) -> [Bang] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 1, trimmed.hasPrefix("!"), !trimmed.contains(where: \.isWhitespace), limit > 0
        else { return [] }
        let prefix = String(trimmed.dropFirst()).lowercased()
        let hits = BangCatalog.all(custom: custom).filter { $0.trigger.hasPrefix(prefix) }
        let sorted = hits.sorted { lhs, rhs in
            let lhsExact = lhs.trigger == prefix, rhsExact = rhs.trigger == prefix
            if lhsExact != rhsExact { return lhsExact }
            if lhs.trigger.count != rhs.trigger.count { return lhs.trigger.count < rhs.trigger.count }
            return lhs.trigger < rhs.trigger
        }
        return Array(sorted.prefix(limit))
    }
}
