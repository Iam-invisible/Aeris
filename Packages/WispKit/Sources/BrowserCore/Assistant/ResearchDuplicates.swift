import Foundation

/// Flag repeat reading without loading bodies. Only identical cleaned URLs count as exact duplicates.
public enum ResearchDuplicates {
    /// A possible extra tab paired with the tab to keep.
    public struct Match: Identifiable, Sendable {
        public let id: UUID
        public let original: UUID
        public let sameAddress: Bool
    }

    public static func matches(_ items: [(id: UUID, title: String, url: URL)], selected: UUID?) -> [Match] {
        var originals: [(id: UUID, url: URL, words: Set<String>)] = []
        var matches: [Match] = []
        let ordered = items.filter { $0.id == selected } + items.filter { $0.id != selected }
        for item in ordered.prefix(100) {
            guard ["http", "https"].contains(item.url.scheme?.lowercased()) else { continue }
            let address = LinkCleaner.clean(item.url) ?? item.url
            let words = Set(item.title.lowercased().split { !$0.isLetter && !$0.isNumber }
                .filter { $0.count > 2 || $0.contains(where: \.isNumber) }.map(String.init))
            if let exact = originals.first(where: { $0.url == address }) {
                matches.append(Match(id: item.id, original: exact.id, sameAddress: true))
            } else {
                if words.count >= 5, let near = originals.first(where: {
                    $0.words.intersection(words).count * 5 >= $0.words.union(words).count * 4
                }) {
                    matches.append(Match(id: item.id, original: near.id, sameAddress: false))
                }
                originals.append((item.id, address, words))
            }
        }
        return matches
    }
}
