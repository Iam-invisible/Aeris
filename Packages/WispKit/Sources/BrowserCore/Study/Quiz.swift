import Foundation

/// One study item as the model wrote it: a question, its short answer, a few wrong answers for multiple choice
/// and a line on why the answer is right. `QuizBuilder` turns these into flashcards and quiz questions.
public struct StudyItemDraft: Equatable, Sendable {
    public var question: String
    public var answer: String
    public var wrongAnswers: [String]
    public var explanation: String

    public init(question: String, answer: String, wrongAnswers: [String] = [], explanation: String = "") {
        self.question = question
        self.answer = answer
        self.wrongAnswers = wrongAnswers
        self.explanation = explanation
    }
}

/// A quiz question: pick one of a few answers, or type a short one. Either way you get feedback.
public struct QuizQuestion: Equatable, Identifiable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// `answer` is the index of the right choice.
        case multipleChoice(choices: [String], answer: Int)
        case shortAnswer(answer: String)
    }

    public let id: UUID
    public var prompt: String
    public var kind: Kind
    /// Why the answer is right, shown after you answer.
    public var explanation: String

    public init(id: UUID = UUID(), prompt: String, kind: Kind, explanation: String) {
        self.id = id
        self.prompt = prompt
        self.kind = kind
        self.explanation = explanation
    }

    public var isMultipleChoice: Bool {
        if case .multipleChoice = kind { return true }
        return false
    }

    /// The right answer, as text.
    public var answerText: String {
        switch kind {
        case let .multipleChoice(choices, answer): choices.indices.contains(answer) ? choices[answer] : ""
        case let .shortAnswer(answer): answer
        }
    }

    /// Checks a pick (multiple choice) or what was typed (short answer).
    public func check(choice: Int) -> AnswerVerdict {
        guard case let .multipleChoice(_, answer) = kind else { return .incorrect }
        return choice == answer ? .correct : .incorrect
    }

    public func check(typed: String) -> AnswerVerdict {
        AnswerCheck.verdict(typed, expected: answerText)
    }
}

/// What the model's study items become: cleaned up, without repeats, and as both flashcards and a quiz.
public enum QuizBuilder {
    /// The most items one page gives.
    public static let maxItems = 10
    /// Questions and answers longer than this are model rambling, not study material.
    static let maxQuestionLength = 240
    static let maxAnswerLength = 200

    /// Trims, drops empty or overlong items and repeats (same question, or a question that gives its own answer
    /// away), and cleans each wrong answer list.
    public static func clean(_ drafts: [StudyItemDraft], limit: Int = maxItems) -> [StudyItemDraft] {
        var seen = Set<String>()
        var result: [StudyItemDraft] = []
        for draft in drafts {
            let question = tidy(stripLabel(draft.question, labels: ["q", "question"]))
            let answer = tidy(stripLabel(draft.answer, labels: ["a", "answer"]))
            guard !question.isEmpty, !answer.isEmpty, question.count <= maxQuestionLength,
                  answer.count <= maxAnswerLength else { continue }
            let key = AnswerCheck.normalized(question)
            let answerKey = AnswerCheck.normalized(answer)
            guard !key.isEmpty, !answerKey.isEmpty, seen.insert(key).inserted else { continue }
            // "What is photosynthesis?" → "Photosynthesis" is fine; "Photosynthesis makes sugar. What does it make?"
            // with the answer "sugar" at the start of the question is not.
            if answerKey.count > 3, key.hasPrefix(answerKey + " ") { continue }
            var wrongSeen: Set<String> = [answerKey]
            let wrong = draft.wrongAnswers.map { tidy($0) }.filter { option in
                let optionKey = AnswerCheck.normalized(option)
                return !optionKey.isEmpty && option.count <= maxAnswerLength && wrongSeen.insert(optionKey).inserted
            }
            result.append(StudyItemDraft(question: question, answer: answer, wrongAnswers: Array(wrong.prefix(3)),
                                         explanation: tidy(draft.explanation)))
            if result.count >= limit { break }
        }
        return result
    }

    /// Flashcards for the deck: the question on the front, the answer on the back.
    public static func flashcards(from items: [StudyItemDraft], title: String, url: URL?, at date: Date) -> [Flashcard] {
        items.map { Flashcard(front: $0.question, back: $0.answer, sourceTitle: title, sourceURL: url, created: date) }
    }

    /// A quiz: multiple choice where there are at least two wrong answers, short answer otherwise, and every
    /// third short, typeable answer (four words or fewer) asked as short answer for variety. Choices are shuffled
    /// with `generator`, so tests can fix the order.
    public static func quiz<G: RandomNumberGenerator>(from items: [StudyItemDraft], using generator: inout G) -> [QuizQuestion] {
        var questions: [QuizQuestion] = []
        for (index, item) in items.enumerated() {
            let typeable = item.answer.split(whereSeparator: \.isWhitespace).count <= 4
            let asShort = item.wrongAnswers.count < 2 || (typeable && index % 3 == 2)
            if asShort {
                questions.append(QuizQuestion(prompt: item.question, kind: .shortAnswer(answer: item.answer),
                                              explanation: item.explanation))
            } else {
                var choices = [item.answer] + item.wrongAnswers
                choices.shuffle(using: &generator)
                let answer = choices.firstIndex(of: item.answer) ?? 0
                questions.append(QuizQuestion(prompt: item.question, kind: .multipleChoice(choices: choices, answer: answer),
                                              explanation: item.explanation))
            }
        }
        return questions
    }

    public static func quiz(from items: [StudyItemDraft]) -> [QuizQuestion] {
        var generator = SystemRandomNumberGenerator()
        return quiz(from: items, using: &generator)
    }

    /// One line, single spaces, no list marker or wrapping quotes.
    static func tidy(_ text: String) -> String {
        var line = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for marker in ["• ", "- ", "* "] where line.hasPrefix(marker) { line.removeFirst(marker.count) }
        if line.count >= 2, let first = line.first, let last = line.last,
           (first == "\"" && last == "\"") || (first == "“" && last == "”") {
            line = String(line.dropFirst().dropLast())
        }
        return line.trimmingCharacters(in: .whitespaces)
    }

    /// "Q: What…" → "What…".
    static func stripLabel(_ text: String, labels: [String]) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for label in labels {
            for separator in [":", "."] {
                let prefix = label + separator
                if trimmed.lowercased().hasPrefix(prefix) { return String(trimmed.dropFirst(prefix.count)) }
            }
        }
        return trimmed
    }
}

/// How a typed answer compares with the right one.
public enum AnswerVerdict: String, Equatable, Sendable {
    case correct
    /// Most of the important words are there; shown as "Almost".
    case close
    case incorrect

    public var title: String {
        switch self {
        case .correct: "Right"
        case .close: "Almost"
        case .incorrect: "Not quite"
        }
    }
}

/// Forgiving checks for typed answers: case, accents, punctuation, "the/a/an" and small typos don't count
/// against you; the answer's key words in any order do count.
public enum AnswerCheck {
    static let fillerWords: Set<String> = ["a", "an", "the", "of", "to", "and", "in", "is", "it", "its", "by", "for", "on"]

    /// Lowercased, without accents or punctuation, single-spaced.
    public static func normalized(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        let mapped = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }

    static func keyWords(_ text: String) -> [String] {
        let words = normalized(text).split(separator: " ").map(String.init)
        let key = words.filter { !fillerWords.contains($0) }
        return key.isEmpty ? words : key
    }

    public static func verdict(_ typed: String, expected: String) -> AnswerVerdict {
        let given = normalized(typed), wanted = normalized(expected)
        guard !given.isEmpty, !wanted.isEmpty else { return .incorrect }
        if given == wanted { return .correct }
        let wantedWords = keyWords(expected), givenWords = keyWords(typed)
        if wantedWords.joined(separator: " ") == givenWords.joined(separator: " ") { return .correct }
        // A small typo in a short answer: "photosynthsis".
        let compactWanted = wantedWords.joined(), compactGiven = givenWords.joined()
        let allowedTypos = min(2, max(1, compactWanted.count / 7))
        if compactWanted.count >= 4, editDistance(compactGiven, compactWanted, limit: allowedTypos) <= allowedTypos {
            return .correct
        }
        // Every key word present, in any order (each allowing a typo in a longer word).
        let matched = wantedWords.filter { word in givenWords.contains { matches($0, word) } }.count
        if matched == wantedWords.count, givenWords.count <= wantedWords.count * 2 + 2 { return .correct }
        if wantedWords.count >= 2, Double(matched) / Double(wantedWords.count) >= 0.5 { return .close }
        return .incorrect
    }

    static func matches(_ given: String, _ wanted: String) -> Bool {
        if given == wanted { return true }
        guard wanted.count >= 5 else { return false }
        return editDistance(given, wanted, limit: 1) <= 1
    }

    /// Levenshtein distance, stopping early once it's past `limit` (returns `limit + 1` then).
    static func editDistance(_ a: String, _ b: String, limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > limit { return limit + 1 }
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            var rowMin = current[0]
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                rowMin = min(rowMin, current[j])
            }
            if rowMin > limit { return limit + 1 }
            previous = current
        }
        return previous[b.count]
    }
}

/// A finished (or running) quiz's tally.
public struct QuizScore: Equatable, Sendable {
    public var answered = 0
    public var correct = 0
    public var close = 0

    public init() {}

    public mutating func record(_ verdict: AnswerVerdict) {
        answered += 1
        switch verdict {
        case .correct: correct += 1
        case .close: close += 1
        case .incorrect: break
        }
    }

    /// "Count it as right" on a typed answer the check missed (a synonym, say): moves it to the right column.
    public mutating func countAsRight(_ verdict: AnswerVerdict) {
        switch verdict {
        case .correct: return
        case .close: close -= 1
        case .incorrect: break
        }
        correct += 1
    }

    /// "4 of 5 right" (with "1 almost" when some were close).
    public var summary: String {
        var text = "\(correct) of \(answered) right"
        if close > 0 { text += ", \(close) almost" }
        return text
    }

    /// A kind word for the end of the quiz.
    public var cheer: String {
        guard answered > 0 else { return "" }
        let share = Double(correct) / Double(answered)
        if share >= 0.9 { return "You know this well." }
        if share >= 0.6 { return "Nice work. Save the ones you missed to review them later." }
        return "Worth another look. Save these cards and they'll come back to you."
    }
}
