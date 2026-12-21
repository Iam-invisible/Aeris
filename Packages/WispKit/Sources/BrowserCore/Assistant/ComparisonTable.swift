import Foundation

/// A side-by-side table of a few open tabs (products, places, plans), made by the on-device model from the
/// pages' text. The model suggests rows; this cleans them up so the table is always well-formed.
public struct ComparisonTable: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public var label: String
        /// One value per column, in column order. "—" where a page doesn't say.
        public var values: [String]
        public var id: String { label }
    }

    /// The tabs being compared, as column headers.
    public var columns: [String]
    public var rows: [Row]

    public static let minTabs = 2
    public static let maxTabs = 4
    public static let maxRows = 12
    static let missing = "—"

    /// Builds the table from the model's rows: values padded or cut to the column count, blank and duplicate
    /// rows dropped, rows where no page says anything dropped, at most `maxRows`.
    public static func make(columns: [String], rows: [(label: String, values: [String])]) -> ComparisonTable {
        var seen = Set<String>()
        var cleaned: [Row] = []
        for row in rows {
            let label = clean(row.label)
            guard !label.isEmpty, seen.insert(label.lowercased()).inserted else { continue }
            var values = row.values.prefix(columns.count).map { value -> String in
                let text = clean(value)
                let lowered = text.lowercased()
                return text.isEmpty || ["n/a", "unknown", "not mentioned", "none", "-", "—"].contains(lowered)
                    ? missing : text
            }
            while values.count < columns.count { values.append(missing) }
            guard values.contains(where: { $0 != missing }) else { continue }
            cleaned.append(Row(label: label, values: values))
            if cleaned.count == maxRows { break }
        }
        return ComparisonTable(columns: columns.map(clean), rows: cleaned)
    }

    /// The table as Markdown, for Copy.
    public var markdown: String {
        func line(_ cells: [String]) -> String {
            "| " + cells.map { $0.replacingOccurrences(of: "|", with: "\\|") }.joined(separator: " | ") + " |"
        }
        var lines = [line([""] + columns), line(Array(repeating: "---", count: columns.count + 1))]
        lines += rows.map { line([$0.label] + $0.values) }
        return lines.joined(separator: "\n")
    }

    private static func clean(_ text: String) -> String {
        let single = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let trimmed = single.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "*_`")))
        return trimmed.count > 80 ? String(trimmed.prefix(80)) + "…" : trimmed
    }
}

extension AssistantPrompts {
    public static let compareInstructions = """
        You compare a few web pages side by side, such as products, places or plans. Pick up to 10 things worth \
        comparing that most of the pages mention, like price, size, rating or key features. For each, give one \
        short value per page, in page order, using only what the page says. Write "—" when a page doesn't say. \
        Keep every value under 8 words.
        """

    /// The pages' titles and the start of their text, cut so all of them fit the on-device model's context.
    public static func comparePrompt(pages: [(title: String, text: String)], budget: Int = 6000) -> String {
        let share = max(400, budget / max(pages.count, 1))
        var parts = ["Compare these \(pages.count) pages:"]
        for (index, page) in pages.enumerated() {
            let text = page.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            parts.append("Page \(index + 1): \(singleLine(page.title))\n\(String(text.prefix(share)))")
        }
        return parts.joined(separator: "\n\n")
    }
}
