import Foundation

/// One thing the assistant remembers about the person using Wisp, written to them ("You're studying
/// biology"), so the list in Settings reads naturally and each line can be deleted on its own.
public struct MemoryFact: Codable, Equatable, Identifiable, Sendable {
    public enum Source: String, Codable, Sendable {
        /// They said "remember that …".
        case told
        /// The assistant picked it up from a chat (Memory about you set to Automatically).
        case learned
    }

    public var id: UUID
    public var text: String
    public var added: Date
    public var source: Source

    public init(id: UUID = UUID(), text: String, added: Date = .now, source: Source) {
        self.id = id
        self.text = text
        self.added = added
        self.source = source
    }
}

/// Everything the assistant remembers across chats ("Memory about you"), with the rules for adding,
/// replacing and forgetting, and the short block the model reads. A value type so the rules are easy to test;
/// `AssistantMemoryStore` (Features/Assistant) keeps it on disk.
public struct AssistantMemory: Codable, Equatable, Sendable {
    public private(set) var facts: [MemoryFact] = []

    /// Oldest facts go first past this many.
    public static let maxFacts = 100
    /// At most this much of the memory goes into a prompt, newest facts first, so it fits the small context.
    public static let promptBudget = 800

    public init(facts: [MemoryFact] = []) {
        self.facts = facts
    }

    /// Adds a fact in its tidy form. A fact that says the same as one already kept replaces it (so "You're in
    /// year 2" can become "You're in year 3" without piling up). Returns nil for anything too short, too long,
    /// or private (see `MemoryText.isPrivate`).
    @discardableResult
    public mutating func add(_ raw: String, source: MemoryFact.Source, now: Date = .now) -> MemoryFact? {
        guard let text = MemoryText.tidied(raw) else { return nil }
        let fact = MemoryFact(text: text, added: now, source: source)
        facts.removeAll { MemoryText.similarity($0.text, text) >= MemoryText.sameFactThreshold }
        facts.append(fact)
        if facts.count > Self.maxFacts { facts.removeFirst(facts.count - Self.maxFacts) }
        return fact
    }

    public mutating func remove(_ id: UUID) {
        facts.removeAll { $0.id == id }
    }

    public mutating func removeAll() {
        facts = []
    }

    /// "Forget that I'm a nurse": the facts that best match the words, or none when nothing is close.
    @discardableResult
    public mutating func forget(matching words: String) -> [MemoryFact] {
        let target = MemoryText.secondPerson(words)
        let scored = facts.map { ($0, MemoryText.overlap(of: target, in: $0.text)) }
        guard let best = scored.map(\.1).max(), best >= 0.5 else { return [] }
        let gone = scored.filter { $0.1 >= best - 0.001 }.map(\.0)
        let ids = Set(gone.map(\.id))
        facts.removeAll { ids.contains($0.id) }
        return gone
    }

    /// What the model reads about the user: newest facts first, as long as they fit `promptBudget`. Nil when
    /// there's nothing to say.
    public func promptBlock(maxCharacters: Int = promptBudget) -> String? {
        var lines: [String] = []
        var used = 0
        for fact in facts.reversed() {
            let line = "- " + MemoryText.thirdPerson(fact.text)
            guard used + line.count + 1 <= maxCharacters else { break }
            lines.append(line)
            used += line.count + 1
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
