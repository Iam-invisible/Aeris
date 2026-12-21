import Foundation

/// The wording rules for remembered facts: turning "I'm a nurse" into "You're a nurse" (how Settings shows
/// it) and "The user is a nurse" (how the model reads it), keeping private things out, and telling when two
/// facts say the same thing. Plain word rules, no model call.
public enum MemoryText {
    /// Two facts at least this alike (shared words) are the same fact, and the newer one wins.
    static let sameFactThreshold = 0.7
    static let minLength = 6
    static let maxLength = 160

    /// Topics never kept, even when someone says them: health, beliefs, money and ways to reach or find
    /// someone. The assistant can still use them inside the chat where they were said.
    static let privateWords: Set<String> = [
        // health
        "diagnosed", "diagnosis", "illness", "disease", "cancer", "diabetes", "hiv", "pregnant", "pregnancy",
        "depression", "depressed", "anxiety", "adhd", "autism", "autistic", "therapy", "therapist", "medication",
        "medications", "disability", "disabled", "surgery", "addiction", "addicted", "suicidal", "mental",
        // beliefs and identity
        "religion", "religious", "christian", "muslim", "jewish", "hindu", "buddhist", "atheist", "gay", "lesbian",
        "bisexual", "transgender", "queer", "sexuality", "democrat", "republican", "conservative", "liberal",
        "politics", "political", "immigration", "undocumented", "ethnicity",
        // money and secrets
        "salary", "income", "debt", "password", "passwords", "passcode", "ssn", "social security",
        "credit card", "account number", "iban", "routing",
        // where to find someone
        "address", "phone", "email", "e mail",
    ]

    /// A fact ready to keep ("You're a nurse"), or nil when it's too short, too long, a question, or private.
    public static func tidied(_ raw: String) -> String? {
        var text = AssistantPrompts.singleLine(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'‘’ "))
        while let last = text.last, ".!;,".contains(last) { text.removeLast() }
        text = secondPerson(text)
        guard text.count >= minLength, text.count <= maxLength, !text.hasSuffix("?"), !isPrivate(text) else { return nil }
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// True when the text touches a topic that's never remembered, or holds an email address or a long number.
    public static func isPrivate(_ text: String) -> Bool {
        let normalized = " " + PageControlMatcher.normalized(text) + " "
        if privateWords.contains(where: { normalized.contains(" \($0) ") }) { return true }
        if text.contains("@") { return true }
        // Phone, card and account numbers: six or more digits in a row (spaces and dashes allowed).
        var run = 0
        for character in text {
            if character.isNumber { run += 1 } else if character != " " && character != "-" { run = 0 }
            if run >= 6 { return true }
        }
        return false
    }

    /// "I'm a nurse and my cat is Bo" → "You're a nurse and your cat is Bo". Leaves text already about "you".
    public static func secondPerson(_ text: String) -> String {
        swapped(text, pairs: [Pair("i", "am"): "you are", Pair("i", "was"): "you were"], words: [
            "i": "you", "i'm": "you're", "im": "you're", "i've": "you've", "i'd": "you'd", "i'll": "you'll",
            "my": "your", "mine": "yours", "me": "you", "myself": "yourself",
        ])
    }

    /// "You're a nurse" → "The user is a nurse", for the model, which would read "you" as itself.
    public static func thirdPerson(_ fact: String) -> String {
        swapped(fact, pairs: [Pair("you", "are"): "the user is", Pair("you", "were"): "the user was"], words: [
            "you": "the user", "you're": "the user is", "you've": "the user has", "you'd": "the user would",
            "you'll": "the user will", "your": "the user's", "yours": "the user's", "yourself": "themselves",
        ])
    }

    /// Replaces whole words (and two-word pairs first), keeping trailing punctuation and a capital at the start.
    private static func swapped(_ text: String, pairs: [Pair: String], words map: [String: String]) -> String {
        let tokens = text.replacingOccurrences(of: "’", with: "'").split(separator: " ").map(String.init)
        func split(_ token: String) -> (word: String, tail: String) {
            let tail = String(token.reversed().prefix { $0.isPunctuation && $0 != "'" }.reversed())
            return (String(token.dropLast(tail.count)).lowercased(), tail)
        }
        var output: [String] = []
        var index = 0
        while index < tokens.count {
            let (word, tail) = split(tokens[index])
            var replacement: String?
            var used = 1
            if index + 1 < tokens.count, tail.isEmpty {
                let next = split(tokens[index + 1])
                if let pair = pairs[Pair(word, next.word)] {
                    replacement = pair + next.tail
                    used = 2
                }
            }
            if replacement == nil, let single = map[word] { replacement = single + tail }
            if var replacement {
                if output.isEmpty { replacement = replacement.prefix(1).uppercased() + replacement.dropFirst() }
                output.append(replacement)
            } else {
                output.append(tokens[index])
            }
            index += used
        }
        return output.joined(separator: " ")
    }

    private struct Pair: Hashable {
        let first: String, second: String
        init(_ first: String, _ second: String) { self.first = first; self.second = second }
    }

    /// How alike two facts are: shared words over all words (0…1), ignoring case and punctuation.
    public static func similarity(_ a: String, _ b: String) -> Double {
        let left = wordSet(a), right = wordSet(b)
        guard !left.isEmpty, !right.isEmpty else { return 0 }
        return Double(left.intersection(right).count) / Double(left.union(right).count)
    }

    /// How much of `query` appears in `text` (0…1), for "forget that I'm a nurse".
    static func overlap(of query: String, in text: String) -> Double {
        let wanted = wordSet(query).subtracting(["you", "your", "re", "are", "that", "the", "a", "an", "about"])
        guard !wanted.isEmpty else { return 0 }
        return Double(wanted.intersection(wordSet(text)).count) / Double(wanted.count)
    }

    private static func wordSet(_ text: String) -> Set<String> {
        Set(PageControlMatcher.normalized(normalizedApostrophes(text)).split(separator: " ").map(String.init))
    }

    private static func normalizedApostrophes(_ text: String) -> String {
        text.replacingOccurrences(of: "’", with: "'")
    }
}
