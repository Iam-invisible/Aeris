import Foundation

/// A term the page itself points out (bold, a definition, a link in the text), and how often the text uses it.
public struct IdeaCandidate: Equatable, Sendable {
    public var text: String
    public var key: String
    public var count: Int
    /// Bold or marked as a definition, rather than only a link.
    public var isMarked: Bool

    public init(text: String, key: String, count: Int, isMarked: Bool) {
        self.text = text
        self.key = key
        self.count = count
        self.isMarked = isMarked
    }
}

/// What a page has for you: ideas you've met, and its main ones you haven't.
///
/// Why candidates come from the page's own emphasis: writers bold and link the words that matter, so no model is needed
/// and it costs a few milliseconds. Counting every unknown word would call half the page "new".
public struct PageIdeas: Equatable, Sendable {
    public static let maximumFresh = 6

    /// Keys of the ideas you've met, in page order.
    public var known: [String]
    public var fresh: [IdeaCandidate]

    public init(known: [String], fresh: [IdeaCandidate]) {
        self.known = known
        self.fresh = fresh
    }

    public init(known: [String], candidates: [IdeaCandidate]) {
        self.known = known
        let knownKeys = Set(known)
        func score(_ candidate: IdeaCandidate) -> Int {
            min(candidate.count, 12) + (candidate.isMarked ? 4 : 0) + (candidate.key.contains(" ") ? 4 : 0)
        }
        // Used twice at least: a term mentioned once in passing isn't what the page is about.
        let ranked = candidates.enumerated()
            .filter { $0.element.count >= 2 && !knownKeys.contains($0.element.key) && IdeaTerm.isWorthMarking($0.element.text) }
            .sorted { a, b in
                let (first, second) = (score(a.element), score(b.element))
                return first != second ? first > second : a.offset < b.offset
            }
        var taken = known.map { Set($0.split(separator: " ")) }
        var fresh: [(offset: Int, element: IdeaCandidate)] = []
        for candidate in ranked where fresh.count < Self.maximumFresh {
            // "Membrane" isn't new next to "cell membrane".
            let words = Set(candidate.element.key.split(separator: " "))
            guard !taken.contains(where: words.isSubset) else { continue }
            taken.append(words)
            fresh.append(candidate)
        }
        // Page order, so "Next" walks down the page.
        self.fresh = fresh.sorted { $0.offset < $1.offset }.map(\.element)
    }

    /// Whether the page is worth a word without being asked: it has to connect to what you know and have more to offer.
    public var isWorthOffering: Bool { known.count >= 2 && !fresh.isEmpty }

    /// "4 ideas you've met, 3 new"
    public var summary: String {
        let met = known.count == 1 ? "1 idea you've met" : "\(known.count) ideas you've met"
        return switch (known.isEmpty, fresh.isEmpty) {
        case (false, false): "\(met), \(fresh.count) new"
        case (false, true): "\(met), nothing looks new"
        case (true, false): fresh.count == 1 ? "1 new idea here" : "\(fresh.count) new ideas here"
        case (true, true): "No key ideas found on this page"
        }
    }
}
