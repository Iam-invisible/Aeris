import Foundation

/// What counts as an "idea" in text, and how two spellings of it are compared.
///
/// Why its own rules: "Mitochondria", "the mitochondria" and "mitochondria," are one idea, and "cells" is "cell".
/// The page script folds words the same way (`IdeaScripts`), so a change here needs the same change there; the web-view
/// tests run both on the same words.
public enum IdeaTerm {
    /// Longer phrases are sentences, not ideas.
    public static let maximumWords = 5

    /// The words an idea is matched by: folded (no case, accents or punctuation), without a leading article, plurals
    /// made singular.
    public static func words(_ text: String) -> [String] {
        var words = AnswerCheck.normalized(text).split(separator: " ").map(String.init)
        while words.count > 1, let first = words.first, ["a", "an", "the"].contains(first) { words.removeFirst() }
        return words.map(stem)
    }

    public static func key(_ text: String) -> String { words(text).joined(separator: " ") }

    /// Takes off an English plural: "theories" → "theory", "cells" → "cell"; "class", "virus" and "osmosis" stay.
    static func stem(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s") else { return word }
        if word.count > 4, word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if word.hasSuffix("ss") || word.hasSuffix("us") || word.hasSuffix("is") { return word }
        return String(word.dropLast())
    }

    /// Whether `text` is worth marking on pages: a short phrase that means something by itself. Everyday words are out,
    /// since underlining "water" on every page would be noise.
    public static func isWorthMarking(_ text: String) -> Bool {
        let words = words(text)
        guard !words.isEmpty, words.count <= maximumWords else { return false }
        let meaningful = words.filter { word in !AnswerCheck.fillerWords.contains(word) && word.contains(where: \.isLetter) }
        guard !meaningful.isEmpty else { return false }
        if words.count > 1 { return meaningful.contains { !everydayWords.contains($0) && $0.count > 2 } }
        let word = words[0]
        guard !everydayWords.contains(word) else { return false }
        // Short single words only as acronyms: "DNA", "ATP".
        let letters = text.filter(\.isLetter)
        return word.count >= 5 || (letters.count >= 3 && letters == letters.uppercased() && letters != letters.lowercased())
            || (word.count == 4 && text.first?.isUppercase == true)
    }

    /// The text as a title: one line, without quotes, a leading article or punctuation around it.
    public static func tidy(_ text: String) -> String {
        var result = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”‘’.,;:!?()[]"))
        for article in ["the ", "a ", "an "] where result.lowercased().hasPrefix(article) && result.count > article.count {
            result = String(result.dropFirst(article.count))
            break
        }
        return result
    }

    /// The ideas a flashcard is about: the thing its question names, and its answer when that's a short name.
    /// "What does “osmosis” mean?" → osmosis. "Which organelle makes ATP?" / "Mitochondria" → Mitochondria.
    public static func terms(front: String, back: String) -> [String] {
        var found: [String] = []
        let question = front.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let isQuestion = question.hasSuffix("?")
        // With the idea in quotes, the answer is its meaning, however short.
        if let quoted = quoted(in: question) {
            let term = tidy(quoted)
            return isWorthMarking(term) ? [term] : []
        } else if let subject = subject(of: question) {
            found.append(subject)
        } else if !isQuestion, words(question).count <= 4 {
            found.append(question)
        }
        if isQuestion || question.contains("___"), words(back).count <= 3 { found.append(back) }
        var seen = Set<String>()
        return found.map(tidy).filter { isWorthMarking($0) && seen.insert(key($0)).inserted }
    }

    /// The one quoted phrase in a question, if there is exactly one.
    private static func quoted(in text: String) -> String? {
        for (open, close) in [("“", "”"), ("\"", "\"")] {
            guard let start = text.range(of: open),
                  let end = text.range(of: close, range: start.upperBound..<text.endIndex) else { continue }
            let phrase = String(text[start.upperBound..<end.lowerBound])
            return words(phrase).count <= maximumWords ? phrase : nil
        }
        return nil
    }

    /// "What is photosynthesis?" → "photosynthesis"; "Define osmosis" → "osmosis".
    private static func subject(of question: String) -> String? {
        let lower = question.lowercased()
        let openings = ["what is ", "what are ", "what was ", "what were ", "what's ", "who is ", "who was ", "who were ",
                        "define ", "define: ", "explain ", "describe "]
        guard let opening = openings.first(where: lower.hasPrefix) else { return nil }
        let rest = String(question.dropFirst(opening.count))
        return words(rest).count <= maximumWords ? rest : nil
    }

    /// Single words too common to be ideas, already singular. Short on purpose: longer rare words pass.
    static let everydayWords: Set<String> = [
        "about", "above", "after", "again", "also", "always", "animal", "answer", "area", "article", "author", "because",
        "before", "below", "between", "black", "blue", "body", "book", "both", "cause", "change", "child", "children",
        "city", "click", "color", "colour", "common", "company", "contact", "content", "country", "daily", "data", "date",
        "decrease", "different", "down", "during", "earth", "edit", "email", "example", "false", "family", "figure",
        "first", "five", "food", "form", "four", "green", "group", "half", "head", "heat", "help", "here", "high", "history",
        "home", "house", "human", "image", "important", "increase", "information", "large", "last", "learn", "less", "life",
        "light", "like", "link", "list", "long", "main", "many", "month", "more", "most", "movie", "music", "name", "never",
        "news", "next", "night", "none", "number", "often", "online", "open", "other", "page", "paper", "part", "people",
        "person", "picture", "place", "plant", "point", "problem", "question", "read", "reference", "result", "same",
        "school", "science", "search", "second", "section", "share", "short", "side", "sign", "site", "size", "small",
        "some", "source", "start", "state", "stop", "story", "student", "study", "subscribe", "system", "table", "text",
        "thing", "third", "this", "three", "time", "today", "true", "type", "under", "update", "user", "value", "version",
        "video", "view", "water", "website", "week", "white", "woman", "word", "work", "world", "year", "your",
    ]
}
