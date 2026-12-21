import Foundation

/// Where you met an idea before: one flashcard, explanation or highlight.
public struct IdeaSource: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        /// A saved flashcard. `isNew` means you haven't reviewed it yet.
        case card(due: Date, isNew: Bool)
        /// A term "Explain simply" explained to you.
        case explained
        /// Something you highlighted.
        case highlight
    }

    public var kind: Kind
    /// The answer, the meaning, or the highlighted words.
    public var text: String
    public var title: String
    public var url: URL?
    public var date: Date

    public var id: String { "\(kind)|\(date.timeIntervalSince1970)|\(text)" }

    public init(kind: Kind, text: String, title: String, url: URL?, date: Date) {
        self.kind = kind
        self.text = text
        self.title = title
        self.url = url
        self.date = date
    }

    /// Whether it's a card you've learned and are due to see again.
    public func isDueForReview(at now: Date) -> Bool {
        if case .card(let due, let isNew) = kind { !isNew && due <= now } else { false }
    }
}

/// An idea you've met: its name and every place Wisp can show you met it, newest first.
public struct KnownIdea: Equatable, Sendable, Identifiable {
    /// `IdeaTerm.key` of the name.
    public var id: String
    public var name: String
    public var sources: [IdeaSource]

    public init(id: String, name: String, sources: [IdeaSource]) {
        self.id = id
        self.name = name
        self.sources = sources
    }

    /// When you first met it.
    public var firstMet: Date? { sources.map(\.date).min() }
}

/// A term "Explain simply" explained, kept so pages can remind you of it.
public struct ExplainedIdea: Codable, Equatable, Sendable {
    public var term: String
    public var meaning: String
    public var title: String
    public var url: URL?
    public var date: Date

    public init(term: String, meaning: String, title: String, url: URL?, date: Date) {
        self.term = term
        self.meaning = meaning
        self.title = title
        self.url = url
        self.date = date
    }
}

/// The explained terms, newest last, each once. They say where you read something, so they go when history does.
public struct ExplainedIdeas: Codable, Equatable, Sendable {
    public private(set) var ideas: [ExplainedIdea] = []
    public static let maximum = 1_000

    public init() {}

    public mutating func add(_ new: [ExplainedIdea]) {
        var latest: [String: ExplainedIdea] = [:]
        var order: [String] = []
        for idea in new where IdeaTerm.isWorthMarking(idea.term) {
            let key = IdeaTerm.key(idea.term)
            if latest.updateValue(idea, forKey: key) == nil { order.append(key) }
        }
        guard !order.isEmpty else { return }
        ideas.removeAll { latest[IdeaTerm.key($0.term)] != nil }
        ideas += order.compactMap { latest[$0] }
        if ideas.count > Self.maximum { ideas.removeFirst(ideas.count - Self.maximum) }
    }

    public mutating func removeAll() { ideas = [] }

    public mutating func remove(where shouldRemove: (ExplainedIdea) -> Bool) { ideas.removeAll(where: shouldRemove) }
}

/// Everything you've met, by `IdeaTerm.key`: built from flashcards, explained terms and highlights.
///
/// Why only those three: each is something you did on purpose. Having opened a page doesn't mean you know what's on it,
/// and a browser that says "you know this" when you don't is worse than one that says nothing.
public struct IdeaLibrary: Equatable, Sendable {
    public private(set) var ideas: [String: KnownIdea] = [:]

    public init(cards: [Flashcard] = [], explained: [ExplainedIdea] = [], highlights: [PageHighlights] = []) {
        for card in cards {
            let source = IdeaSource(kind: .card(due: card.schedule.due, isNew: card.schedule.isNew), text: card.back,
                                    title: card.sourceTitle, url: card.sourceURL, date: card.created)
            for term in IdeaTerm.terms(front: card.front, back: card.back) {
                // When the card's answer is the idea itself, its question says more.
                var source = source
                if IdeaTerm.key(term) == IdeaTerm.key(card.back) { source.text = card.front }
                add(term, source)
            }
        }
        for idea in explained where IdeaTerm.isWorthMarking(idea.term) {
            add(IdeaTerm.tidy(idea.term), IdeaSource(kind: .explained, text: idea.meaning, title: idea.title, url: idea.url,
                                                     date: idea.date))
        }
        var passages: [(words: [String], source: IdeaSource)] = []
        for page in highlights {
            for highlight in page.highlights {
                let source = IdeaSource(kind: .highlight, text: highlight.quote.exact, title: page.title, url: page.url,
                                        date: highlight.created)
                let words = IdeaTerm.words(highlight.quote.exact)
                if words.count <= 4, IdeaTerm.isWorthMarking(highlight.quote.exact) {
                    add(IdeaTerm.tidy(highlight.quote.exact), source)
                } else {
                    passages.append((words, source))
                }
            }
        }
        // A longer highlight isn't an idea, but it's worth showing with the ideas it mentions.
        for (words, source) in passages {
            var mentioned = Set<String>()
            for start in words.indices {
                for length in 1...IdeaTerm.maximumWords where start + length <= words.count {
                    let key = words[start..<(start + length)].joined(separator: " ")
                    if ideas[key] != nil, mentioned.insert(key).inserted { ideas[key]?.sources.append(source) }
                }
            }
        }
        for key in ideas.keys { ideas[key]?.sources.sort { $0.date > $1.date } }
    }

    public var isEmpty: Bool { ideas.isEmpty }

    private mutating func add(_ name: String, _ source: IdeaSource) {
        let key = IdeaTerm.key(name)
        guard !key.isEmpty else { return }
        if ideas[key] == nil { ideas[key] = KnownIdea(id: key, name: name, sources: []) }
        ideas[key]?.sources.append(source)
    }
}
