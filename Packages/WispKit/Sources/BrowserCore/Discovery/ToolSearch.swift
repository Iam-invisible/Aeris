import Foundation

/// Finds tools by what people type in the command bar.
///
/// Why: the command bar is where people already type, so it should find any tool, by its name or by the
/// words students use for it ("pomodoro" finds Start a study session). A leading "/" or ">" asks for tools
/// only, and lists all of them when nothing follows. Plain typing needs two or more letters, so typing a
/// URL or a search never fills the list with tools.
public enum ToolSearch {
    /// True when the input asks for tools only: it starts with "/" or ">".
    public static func isToolQuery(_ input: String) -> Bool {
        guard let first = input.trimmingCharacters(in: .whitespaces).first else { return false }
        return first == "/" || first == ">"
    }

    /// The text after "/" or ">", or nil when the input isn't a tool query.
    public static func toolQuery(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        guard isToolQuery(trimmed) else { return nil }
        return String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
    }

    /// The tools matching `input`, best first; ties keep the order of `tools`.
    /// - Parameter input: what's in the command bar, with or without a leading "/" or ">".
    public static func matches(_ input: String, in tools: [WispTool] = WispTool.allCases, limit: Int = 6) -> [WispTool] {
        guard limit > 0 else { return [] }
        let slash = toolQuery(input)
        let query = normalized(slash ?? input.trimmingCharacters(in: .whitespaces))
        if query.isEmpty {
            guard slash != nil else { return [] }
            // Grouped, with groups in the order `tools` brings them up (a place's own tools first).
            var order: [WispToolCategory] = []
            for tool in tools where !order.contains(tool.category) { order.append(tool.category) }
            return Array(byCategory(tools, order: order).prefix(limit))
        }
        let short = query.count < 2 && slash == nil
        let scored = tools.enumerated().compactMap { index, tool -> (WispTool, Int, Int)? in
            guard let score = score(query, tool, shortQuery: short) else { return nil }
            return (tool, score, index)
        }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.prefix(limit).map(\.0)
    }

    /// `tools` grouped in `WispToolCategory` order (or `order`), keeping their order within a group.
    public static func byCategory(_ tools: [WispTool], order: [WispToolCategory] = WispToolCategory.allCases) -> [WispTool] {
        let rest = WispToolCategory.allCases.filter { !order.contains($0) }
        return (order + rest).flatMap { category in tools.filter { $0.category == category } }
    }

    /// Every tool in the order a place lists them: its own groups first, and within a group its favorite tools
    /// first. Pass it as `tools` to `matches` so ties go to what fits the place.
    public static func ordered(for place: SpacePlace, tools: [WispTool] = WispTool.allCases) -> [WispTool] {
        let favored = place.favoredTools
        let sorted = tools.enumerated().sorted { a, b in
            let fa = favored.firstIndex(of: a.element) ?? Int.max
            let fb = favored.firstIndex(of: b.element) ?? Int.max
            return fa != fb ? fa < fb : a.offset < b.offset
        }.map(\.element)
        return byCategory(sorted, order: place.categoryOrder)
    }

    // MARK: - Scoring

    /// Higher is better; nil means no match. A one-letter plain query only matches a keyword exactly.
    static func score(_ query: String, _ tool: WispTool, shortQuery: Bool) -> Int? {
        let keywords = tool.keywords.map(normalized)
        if shortQuery { return keywords.contains(query) ? 700 : nil }
        let title = normalized(tool.title)
        if title.hasPrefix(query) { return 1000 }
        let tokens = words(query)
        let titleWords = words(title)
        if tokens.allSatisfy({ token in titleWords.contains { $0.hasPrefix(token) } }) { return 800 }
        if keywords.contains(query) { return 700 }
        if keywords.contains(where: { $0.hasPrefix(query) }) { return 600 }
        let keywordWords = keywords.flatMap(words)
        if tokens.allSatisfy({ token in keywordWords.contains { $0.hasPrefix(token) } || titleWords.contains { $0.hasPrefix(token) } }) {
            return 500
        }
        if query.count >= 3, let gaps = subsequenceGaps(query, in: title) { return max(100, 300 - gaps * 10) }
        return nil
    }

    /// How many letters are skipped when `query` is read in order inside `text`, or nil if it isn't there.
    static func subsequenceGaps(_ query: String, in text: String) -> Int? {
        var gaps = 0
        var started = false
        var remaining = query.filter { $0 != " " }[...]
        for character in text where !remaining.isEmpty {
            if character == remaining.first {
                remaining = remaining.dropFirst()
                started = true
            } else if started, character != " " {
                gaps += 1
            }
        }
        return remaining.isEmpty ? gaps : nil
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .lowercased()
            .trimmingCharacters(in: .whitespaces)
    }

    static func words(_ text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber && $0 != ";" }.map(String.init)
    }
}
