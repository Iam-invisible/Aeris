import Foundation

/// One flashcard: a question or term on the front, the answer on the back, where it came from, and when it's
/// next due.
public struct Flashcard: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var front: String
    public var back: String
    /// The page the card was made from.
    public var sourceTitle: String
    public var sourceURL: URL?
    public var created: Date
    public var schedule: CardSchedule

    public init(id: UUID = UUID(), front: String, back: String, sourceTitle: String = "", sourceURL: URL? = nil,
                created: Date) {
        self.id = id
        self.front = front
        self.back = back
        self.sourceTitle = sourceTitle
        self.sourceURL = sourceURL
        self.created = created
        schedule = CardSchedule(due: created)
    }

    private enum CodingKeys: String, CodingKey { case id, front, back, sourceTitle, sourceURL, created, schedule }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        front = (try? c.decodeIfPresent(String.self, forKey: .front)) ?? ""
        back = (try? c.decodeIfPresent(String.self, forKey: .back)) ?? ""
        sourceTitle = (try? c.decodeIfPresent(String.self, forKey: .sourceTitle)) ?? ""
        sourceURL = try? c.decodeIfPresent(URL.self, forKey: .sourceURL)
        created = (try? c.decodeIfPresent(Date.self, forKey: .created)) ?? .distantPast
        schedule = (try? c.decodeIfPresent(CardSchedule.self, forKey: .schedule)) ?? CardSchedule(due: created)
    }
}

/// How many cards a deck has and how many are due, for the panel and the sidebar badge.
public struct DeckCounts: Equatable, Sendable {
    public var total: Int
    public var due: Int
    public var new: Int

    public init(total: Int, due: Int, new: Int) {
        self.total = total
        self.due = due
        self.new = new
    }
}

/// Every Space's flashcards, in one small JSON file (owner-only, like notes). Each Space has its own deck, so
/// a "Biology" Space reviews biology. Decks of Spaces that were deleted stay in the file until cleared.
public struct StudyDecksFile: Codable, Equatable, Sendable {
    /// Cards per Space, keyed by the Space's ID.
    public var decks: [String: [Flashcard]]

    /// A deck never grows past this; the oldest cards go first.
    public static let maxCardsPerDeck = 2_000

    public init(decks: [String: [Flashcard]] = [:]) {
        self.decks = decks
    }

    private enum CodingKeys: String, CodingKey { case decks }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        decks = (try? c.decodeIfPresent([String: [Flashcard]].self, forKey: .decks)) ?? [:]
    }

    public func cards(in space: UUID) -> [Flashcard] { decks[space.uuidString] ?? [] }

    /// Cards due at `date`, the longest-waiting first, new cards after the ones you've seen.
    public func due(in space: UUID, at date: Date) -> [Flashcard] {
        cards(in: space)
            .filter { $0.schedule.isDue(at: date) }
            .sorted { a, b in
                if a.schedule.isNew != b.schedule.isNew { return !a.schedule.isNew }
                return a.schedule.due != b.schedule.due ? a.schedule.due < b.schedule.due : a.created < b.created
            }
    }

    public func counts(in space: UUID, at date: Date) -> DeckCounts {
        let cards = cards(in: space)
        return DeckCounts(total: cards.count, due: cards.filter { $0.schedule.isDue(at: date) }.count,
                          new: cards.filter(\.schedule.isNew).count)
    }

    /// When the next card comes due, for "Next card in 3 h".
    public func nextDue(in space: UUID) -> Date? {
        cards(in: space).map(\.schedule.due).min()
    }

    /// Adds cards to a Space's deck, skipping ones whose front is already there (ignoring case, spacing and
    /// punctuation). Returns how many were added.
    @discardableResult
    public mutating func add(_ new: [Flashcard], to space: UUID) -> Int {
        var deck = cards(in: space)
        var fronts = Set(deck.map { AnswerCheck.normalized($0.front) })
        var added = 0
        for card in new {
            let key = AnswerCheck.normalized(card.front)
            guard !key.isEmpty, !card.back.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  fronts.insert(key).inserted else { continue }
            deck.append(card)
            added += 1
        }
        if deck.count > Self.maxCardsPerDeck {
            deck = Array(deck.sorted { $0.created < $1.created }.suffix(Self.maxCardsPerDeck))
        }
        decks[space.uuidString] = deck
        return added
    }

    /// Whether a card with this front is already in the deck.
    public func contains(front: String, in space: UUID) -> Bool {
        let key = AnswerCheck.normalized(front)
        return cards(in: space).contains { AnswerCheck.normalized($0.front) == key }
    }

    /// Records an answer to a card and schedules it.
    public mutating func review(_ id: UUID, grade: ReviewGrade, in space: UUID, at date: Date,
                                calendar: Calendar = .current) {
        guard var deck = decks[space.uuidString], let index = deck.firstIndex(where: { $0.id == id }) else { return }
        deck[index].schedule = deck[index].schedule.reviewed(grade, at: date, calendar: calendar)
        decks[space.uuidString] = deck
    }

    public mutating func remove(_ id: UUID, from space: UUID) {
        decks[space.uuidString]?.removeAll { $0.id == id }
        if decks[space.uuidString]?.isEmpty == true { decks[space.uuidString] = nil }
    }

    public mutating func removeAll(in space: UUID) {
        decks[space.uuidString] = nil
    }

    /// Reads the file at `url`. A missing file is empty; a damaged one throws.
    public static func load(from url: URL) throws -> StudyDecksFile {
        try PrivateJSONFile.load(StudyDecksFile.self, from: url) ?? StudyDecksFile()
    }

    public func save(to url: URL) throws {
        try PrivateJSONFile.save(self, to: url)
    }
}

/// Reads and writes a small JSON file only you can read (0600), atomically, the way notes are kept. Study
/// decks and lecture notes are personal, like notes.
public enum PrivateJSONFile {
    /// Nil when there's no file yet.
    public static func load<Value: Decodable>(_ type: Value.Type, from url: URL) throws -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(type, from: Data(contentsOf: url))
    }

    public static func save<Value: Encodable>(_ value: Value, to url: URL) throws {
        let fileManager = FileManager.default
        let folder = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(value)
        // Written to a 0600 temporary file first, so it's never readable by others, even for a moment.
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fileManager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: temporary.path])
        }
        do {
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
