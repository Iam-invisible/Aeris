import Foundation

/// One step in the knowledge map: other concepts on a shared page, plus pages explaining the chosen concept.
public struct StudyConnections: Sendable {
    public let pages: [URL]
    public let related: [KnownIdea]

    public init(center: KnownIdea, ideas: [KnownIdea]) {
        var seen = Set<URL>()
        pages = center.sources.compactMap { source in
            guard let url = source.url, seen.insert(url).inserted else { return nil }
            return url
        }
        related = ideas.filter { idea in
            idea.id != center.id && idea.sources.contains { source in source.url.map(seen.contains) == true }
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func matchingCard(_ idea: KnownIdea, due: [Flashcard]) -> Flashcard? {
        due.first { card in
            IdeaTerm.terms(front: card.front, back: card.back).contains { IdeaTerm.key($0) == idea.id }
        }
    }
}
