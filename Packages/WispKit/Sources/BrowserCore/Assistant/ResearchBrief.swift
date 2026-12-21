import Foundation

/// A finding can point only to the sources the user chose. The model never supplies a URL or tab ID.
public struct ResearchBrief: Sendable {
    public static let limit = 6
    /// One statement with valid, one-based citations into the selected excerpts.
    public struct Finding: Sendable, Identifiable {
        public let id = UUID()
        public let text: String
        public let numbers: [Int]
    }

    public let question: String
    public let pages: [PageText]
    public let findings: [Finding]
    public let recommendation: Int?

    public init(question: String, pages: [PageText], claims: [(String, [Int])], choice: Int) {
        self.question = question
        self.pages = pages
        let valid = 1..<(pages.count + 1)
        let checked = claims.prefix(8).compactMap { text, numbers -> Finding? in
            let refs = Set(numbers.filter(valid.contains)).sorted()
            let line = Self.line(text)
            guard !line.isEmpty, !refs.isEmpty else { return nil }
            return Finding(text: line, numbers: refs)
        }
        findings = checked
        recommendation = checked.contains { $0.numbers.contains(choice) } ? choice : nil
    }

    /// Give every source the same space. Keep the start plus relevant passages deeper in long pages.
    public static func excerpts(for question: String, pages: [PageText]) -> [PageText] {
        let terms = Set(question.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            .filter { $0.count > 3 && !["with", "from", "these", "this", "that", "which", "what", "tabs"].contains($0) })
        let price = !terms.isDisjoint(with: ["cheapest", "price", "cost", "expensive", "budget"]) || question.contains("$")
        let share = 5400 / max(1, min(limit, pages.count))
        return pages.prefix(limit).map { page in
            let text = line(String(page.text.prefix(60000)))
            var chunks: [(index: Int, text: String, score: Int)] = []
            var remaining = text[...]
            while !remaining.isEmpty {
                let part = remaining.prefix(share / 4)
                let end = part.count < remaining.count ? (part.lastIndex(of: " ") ?? part.endIndex) : part.endIndex
                let piece = String(remaining[..<end])
                let words = Set(piece.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
                let score = terms.intersection(words).count + (price && piece.contains(where: { "$€£¥".contains($0) }) ? 2 : 0)
                chunks.append((chunks.count, piece, chunks.isEmpty ? Int.max : score))
                remaining = remaining[end...].drop(while: { $0.isWhitespace })
            }
            let best = chunks.sorted { $0.score > $1.score }.prefix(4).sorted { $0.index < $1.index }
            var result = ""
            var previous = -1
            for chunk in best {
                if !result.isEmpty { result += chunk.index == previous + 1 ? " " : " … " }
                result += chunk.text
                previous = chunk.index
            }
            return PageText(title: String(line(page.title).prefix(100)), url: page.url, text: result)
        }
    }

    /// Markdown has real links even when a site provided unusual punctuation in its title.
    public var markdown: String {
        func escape(_ string: String) -> String {
            Self.line(string).map { "\\[]<>*_#`|!()".contains($0) ? "\\" + String($0) : String($0) }.joined()
        }
        func link(_ number: Int) -> String {
            guard let url = pages[number - 1].url, ["https", "http"].contains(url.scheme?.lowercased()),
                  var parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.host != nil else { return "[\(number)]" }
            parts.user = nil
            parts.password = nil
            parts.fragment = nil
            guard let href = parts.url?.absoluteString else { return "[\(number)]" }
            return "[\(number)](<\(href)>)"
        }
        let lines = findings.map { escape($0.text) + " " + $0.numbers.map(link).joined(separator: " ") }
        let sources = pages.enumerated().map { link($0.offset + 1) + " " + escape($0.element.title) }
        return (["# " + escape(question)] + lines + ["## Sources"] + sources).joined(separator: "\n\n")
    }

    private static func line(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// Only redirect explicit cross-tab questions. Keep everyday requests like "close these tabs" in the planner.
    public static func isRequest(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let terms = Set(words)
        guard !terms.isDisjoint(with: ["tabs", "pages", "these", "sources", "articles"]) else { return false }
        return !terms.isDisjoint(with: ["compare", "summarize", "summarise", "research", "differences", "cheapest",
                                         "cheaper", "best", "fastest", "longest", "lowest", "highest", "expensive"])
            || (terms.contains("tabs") && (terms.contains("across") || terms.contains("which")))
    }
}
