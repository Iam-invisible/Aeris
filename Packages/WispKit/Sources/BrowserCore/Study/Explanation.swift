import Foundation

/// How plainly "Explain simply" writes. "Simpler" in the card goes one step down.
public enum ExplainLevel: String, Codable, CaseIterable, Sendable {
    /// Plain words, for a high-school reader.
    case simple
    /// Short sentences and everyday words, for a 12-year-old.
    case simpler

    public var next: ExplainLevel? { self == .simple ? .simpler : nil }
}

/// A hard word from the passage and what it means.
public struct ExplainedTerm: Equatable, Sendable, Identifiable {
    public var term: String
    public var meaning: String
    public var id: String { term.lowercased() }

    public init(term: String, meaning: String) {
        self.term = term
        self.meaning = meaning
    }
}

/// What "Explain simply" shows: the passage in plainer words, plus the hard terms it uses.
public struct SimpleExplanation: Equatable, Sendable {
    public var text: String
    public var terms: [ExplainedTerm]

    public init(text: String, terms: [ExplainedTerm]) {
        self.text = text
        self.terms = terms
    }

    public static let maxTerms = 5

    /// Cleans what the model wrote: single-spaced paragraphs, and only terms that really are in the passage
    /// (a model sometimes "defines" words it made up), without repeats or empty meanings.
    public static func make(text: String, terms: [(term: String, meaning: String)], passage: String) -> SimpleExplanation {
        let paragraphs = text.components(separatedBy: "\n")
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
        let source = AnswerCheck.normalized(passage)
        var seen = Set<String>()
        let cleaned = terms.compactMap { pair -> ExplainedTerm? in
            let term = QuizBuilder.tidy(pair.term).trimmingCharacters(in: CharacterSet(charactersIn: ":.,;"))
            let meaning = QuizBuilder.tidy(pair.meaning)
            let key = AnswerCheck.normalized(term)
            guard !key.isEmpty, !meaning.isEmpty, term.count <= 60, (" " + source + " ").contains(" " + key + " ")
                    || source.contains(key), seen.insert(key).inserted else { return nil }
            return ExplainedTerm(term: term, meaning: meaning)
        }
        return SimpleExplanation(text: paragraphs.joined(separator: "\n\n"), terms: Array(cleaned.prefix(maxTerms)))
    }
}

/// The text "Explain simply" works on: what you selected, tidied, or nil when it isn't worth explaining.
public enum ExplainSelection {
    /// At least this many letters: a single short word is a dictionary lookup, which Look Up does better.
    public static let minimumLength = 12
    /// Longer selections are cut at a sentence end, so the model's small context isn't overrun.
    public static let maximumLength = 2_400

    public static func clean(_ selection: String) -> String? {
        let lines = selection.split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
        let text = lines.joined(separator: "\n")
        guard text.filter(\.isLetter).count >= minimumLength else { return nil }
        guard text.count > maximumLength else { return text }
        let window = text.prefix(maximumLength)
        if let end = window.lastIndex(where: { ".!?".contains($0) }), window.distance(from: window.startIndex, to: end) > maximumLength / 2 {
            return String(window[...end])
        }
        return AssistantPrompts.truncated(text, to: maximumLength)
    }

    /// The selection cut to a short quote for the card's header: "“The mitochondria is…”".
    public static func preview(_ text: String, limit: Int = 90) -> String {
        "“" + AssistantPrompts.truncated(text.split(whereSeparator: \.isWhitespace).joined(separator: " "), to: limit) + "”"
    }
}

/// Plain text from an article's HTML (Reader's article), for the quiz. Block tags become line breaks; entities
/// are decoded. Not a full HTML parser: Readability's output is already clean.
public enum HTMLText {
    public static func plainText(from html: String) -> String {
        var text = html
        for pattern in ["(?is)<(script|style)[^>]*>.*?</\\1>", "(?i)<br\\s*/?>", "(?i)</(p|div|li|h[1-6]|blockquote|tr|section|article)>"] {
            text = text.replacingOccurrences(of: pattern, with: "\n", options: .regularExpression)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
                        "&mdash;": "—", "&ndash;": "–", "&hellip;": "…", "&rsquo;": "’", "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“"]
        for (entity, value) in entities { text = text.replacingOccurrences(of: entity, with: value) }
        text = decodeNumericEntities(text)
        return text.split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// "&#8217;" and "&#x2019;" → "’".
    static func decodeNumericEntities(_ text: String) -> String {
        guard text.contains("&#"), let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);") else { return text }
        var result = ""
        var last = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text), let hex = Range(match.range(at: 1), in: text),
                  let digits = Range(match.range(at: 2), in: text) else { continue }
            result += text[last..<range.lowerBound]
            let value = UInt32(text[digits], radix: text[hex].isEmpty ? 10 : 16)
            result += value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
            last = range.upperBound
        }
        return result + text[last...]
    }
}
