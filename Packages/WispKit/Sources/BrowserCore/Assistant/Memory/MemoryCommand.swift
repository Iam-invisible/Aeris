import Foundation

/// Things said to the assistant about its memory itself: "remember that I'm a nurse", "forget that",
/// "forget everything", "what do you know about me". Handled by plain rules before the model sees the
/// message, so remembering and forgetting always do exactly what was asked.
public enum MemoryCommand: Equatable, Sendable {
    case remember(String)
    case forget(String)
    case forgetAll
    case list

    static let politePrefixes = ["please ", "pls ", "hey ", "ok ", "okay ", "can you ", "could you ", "would you ",
                                 "will you ", "i want you to ", "i'd like you to "]
    /// After "remember", these start a fact about the person ("remember I'm…", "remember my…").
    static let factStarts: Set<String> = ["i", "i'm", "im", "i've", "i'd", "i'll", "my", "we", "we're", "our"]
    static let listPhrases = ["what do you remember about me", "what do you know about me", "what have you remembered",
                              "what have you learned about me", "what did you remember", "show my memories",
                              "show what you remember", "list my memories", "what's in your memory", "what is in your memory"]
    static let forgetAllPhrases = ["forget everything", "forget all", "forget what you know about me",
                                   "forget everything about me", "forget what you remember", "clear your memory",
                                   "erase your memory", "delete your memory", "delete my memories", "clear my memories"]

    public static func parse(_ text: String) -> MemoryCommand? {
        // The prefixes are plain ASCII, so cutting by count keeps the rest of the user's own words and capitals.
        var body = AssistantPrompts.singleLine(text).replacingOccurrences(of: "’", with: "'")
        while let last = body.last, ".!?".contains(last) { body.removeLast() }
        var stripped = true
        while stripped {
            stripped = false
            for prefix in politePrefixes where body.lowercased().hasPrefix(prefix) {
                body.removeFirst(prefix.count)
                stripped = true
            }
        }
        let lower = body.lowercased()
        if listPhrases.contains(where: { lower.hasPrefix($0) }) { return .list }
        if forgetAllPhrases.contains(where: { lower.hasPrefix($0) }) { return .forgetAll }

        func rest(after phrase: String) -> String? {
            guard lower.hasPrefix(phrase) else { return nil }
            let rest = String(body.dropFirst(phrase.count)).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : rest
        }
        for phrase in ["remember that ", "remember this: ", "remember: ", "keep in mind that ", "note that "] {
            if let fact = rest(after: phrase) { return .remember(fact) }
        }
        if let fact = rest(after: "remember "), let first = fact.lowercased().split(separator: " ").first,
           factStarts.contains(String(first)) {
            return .remember(fact)
        }
        for phrase in ["forget that ", "forget about ", "forget "] {
            if let topic = rest(after: phrase) {
                return ["it", "that", "this"].contains(topic.lowercased()) ? nil : .forget(topic)
            }
        }
        return nil
    }
}

/// When it's worth asking the model whether a message told it something lasting about the person: only
/// messages that talk about themselves ("I'm learning Swift", "my exam is in May"), so most questions cost
/// nothing extra.
public enum MemoryLearning {
    static let selfWords: Set<String> = ["i", "i'm", "im", "i've", "i'd", "i'll", "my", "me", "myself", "we", "we're", "our"]
    /// Words that carry no meaning of their own when checking a fact against the message.
    static let fillerWords: Set<String> = ["you", "your", "yours", "re", "are", "is", "a", "an", "the", "and", "or",
                                           "in", "on", "at", "of", "to", "for", "with", "as", "be", "been", "have",
                                           "has", "do", "does", "use", "uses", "using", "like", "likes", "user", "s"]
    /// Things true only for now ("your exam is tomorrow"), not worth remembering.
    static let passingWords = ["today", "tomorrow", "tonight", "yesterday", "this week", "this morning",
                               "this afternoon", "this evening", "right now", "next week", "last night"]

    /// A message worth asking the model about: it talks about the person, isn't a memory command, and
    /// doesn't touch a topic that's never kept (then nothing from it is learned at all).
    public static func mightMentionSelf(_ text: String) -> Bool {
        guard MemoryCommand.parse(text) == nil, !MemoryText.isPrivate(text) else { return false }
        let words = text.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        return words.count >= 3 && !selfWords.isDisjoint(with: words)
    }

    /// Facts that only restate the question ("You want to make a list").
    static let askingStarts = ["you want", "you need", "you'd like", "you would like", "you're asking", "you are asking",
                               "you asked", "you wonder", "you're wondering", "you are wondering", "you're looking for",
                               "you are looking for"]

    /// A fact the model picked out is kept only when it's about the person, lasting, and said in the message:
    /// most of its words (or their stems) must appear there. The small model otherwise invents facts.
    public static func accepts(_ fact: String, from message: String) -> Bool {
        guard fact.lowercased().hasPrefix("you"), MemoryText.tidied(fact) != nil else { return false }
        let normalizedFact = " " + PageControlMatcher.normalized(fact) + " "
        guard !passingWords.contains(where: { normalizedFact.contains(" \($0) ") }) else { return false }
        let lower = fact.lowercased().replacingOccurrences(of: "’", with: "'")
        guard !askingStarts.contains(where: lower.hasPrefix) else { return false }
        let said = Set(PageControlMatcher.normalized(message).split(separator: " ").map { stem(String($0)) })
        let claimed = PageControlMatcher.normalized(fact).split(separator: " ").map(String.init)
            .filter { !fillerWords.contains($0) }.map(stem)
        guard !claimed.isEmpty else { return false }
        let grounded = claimed.filter(said.contains).count
        return Double(grounded) / Double(claimed.count) >= 0.6
    }

    /// The first four letters, so "nursing" matches "nurse" and "studying" matches "study".
    private static func stem(_ word: String) -> String {
        word.count <= 4 ? word : String(word.prefix(4))
    }
}
