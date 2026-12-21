import Foundation

/// Every instruction and prompt sent to the on-device model, in one place so the wording is easy to tune and
/// the page text always fits the model's small context window.
public enum AssistantPrompts {
    /// Characters of page text in one prompt.
    public static let pageTextBudget = 9_000

    public static let generalInstructions = """
        You are a helpful assistant built into a web browser. Be concise and friendly. \
        Write plain text: short paragraphs or simple bullet lists, no headings or tables. \
        If you don't know something or the page doesn't say, say so instead of guessing. \
        Never make up links or web addresses.
        """

    /// General instructions plus the page: its title, address and text (cut to `pageTextBudget`).
    public static func pageInstructions(for page: PageText) -> String {
        var lines = [generalInstructions, "", "Answer questions about this page. Use only what the page says unless asked otherwise.", ""]
        let title = singleLine(page.title)
        if !title.isEmpty { lines.append("Title: \(title)") }
        if let url = page.url { lines.append("Address: \(url.absoluteString)") }
        lines.append("")
        lines.append("Page text:")
        lines.append(truncated(TextChunker.normalized(page.text), to: pageTextBudget))
        return lines.joined(separator: "\n")
    }

    public static let summaryPrompt = """
        Summarize this page in 3 to 5 short bullet points. Start each point with "• ". \
        Cover only the main ideas, with no introduction or closing line.
        """

    public static func chunkSummaryPrompt(_ chunk: String, part: Int, of total: Int) -> String {
        """
        This is part \(part) of \(total) of a long page. Summarize this part in 2 or 3 short bullet points, \
        each starting with "• ". Cover only the main ideas.

        \(chunk)
        """
    }

    public static func combineSummariesPrompt(_ parts: [String]) -> String {
        let body = parts.enumerated().map { "Part \($0.offset + 1):\n\($0.element)" }.joined(separator: "\n\n")
        return """
            These are summaries of the parts of one page, in order. Combine them into one summary of 3 to 5 short \
            bullet points, each starting with "• ". Don't repeat yourself.

            \(body)
            """
    }

    public static let tidyInstructions = """
        You help tidy up browser tabs. Group the tabs by topic. Give each group a short name of 1 to 3 words \
        in sentence case. Put each tab in at most one group, and refer to tabs only by their numbers. \
        Also list the tabs that look finished and could be closed, such as duplicates, search result pages \
        and sign-in pages.
        """

    /// One line per tab: "3. Title — host".
    public static func tidyPrompt(tabs: [(number: Int, title: String, host: String)]) -> String {
        let lines = tabs.map { tab -> String in
            let title = singleLine(tab.title).isEmpty ? "Untitled" : singleLine(tab.title)
            let host = singleLine(tab.host)
            return host.isEmpty ? "\(tab.number). \(title)" : "\(tab.number). \(title) — \(host)"
        }
        return "Here are my open tabs:\n" + lines.joined(separator: "\n")
    }

    public static func downloadNamePrompt(filename: String, pageTitle: String?, host: String?) -> String {
        var lines = ["Suggest a short, descriptive file name for a download, in 2 to 6 words.",
                     "Current name: \(singleLine(filename))"]
        if let pageTitle, !singleLine(pageTitle).isEmpty { lines.append("Downloaded from the page: \(singleLine(pageTitle))") }
        if let host, !singleLine(host).isEmpty { lines.append("Website: \(singleLine(host))") }
        lines.append("Reply with only the new name, without the file extension.")
        return lines.joined(separator: "\n")
    }

    public static func tabNamePrompt(title: String, host: String?) -> String {
        var lines = ["Give this browser tab a short name of 1 to 4 words, in the title's language.",
                     "Keep the words that say what the page is about. Drop the site's name and slogans.",
                     "Tab title: \(singleLine(title))"]
        if let host, !singleLine(host).isEmpty { lines.append("Website: \(singleLine(host))") }
        lines.append("Reply with only the name.")
        return lines.joined(separator: "\n")
    }

    /// `text` cut to at most `limit` characters at a word boundary, with "…" added when it was cut.
    static func truncated(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        guard limit > 0 else { return "…" }
        let window = text.prefix(limit)
        var end = window.endIndex
        if let space = window.lastIndex(where: \.isWhitespace), space > window.startIndex {
            end = space
        }
        return text[..<end].trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    static func singleLine(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
}
