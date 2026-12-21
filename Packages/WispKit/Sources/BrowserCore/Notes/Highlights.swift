import Foundation

/// A highlighted passage, found again by its words: the exact text plus a little of what comes before and after
/// (W3C "text quote" anchoring). Positions and DOM paths break when a page changes; the words usually don't.
public struct TextQuote: Codable, Equatable, Sendable {
    public var exact: String
    public var prefix: String
    public var suffix: String

    public init(exact: String, prefix: String, suffix: String) {
        self.exact = exact
        self.prefix = prefix
        self.suffix = suffix
    }
}

/// One highlight on a page.
public struct Highlight: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var quote: TextQuote
    public var created: Date

    public init(id: UUID = UUID(), quote: TextQuote, created: Date) {
        self.id = id
        self.quote = quote
        self.created = created
    }
}

/// A page's highlights, for Notes ▸ Highlights (grouped by page) and for putting them back on the page.
public struct PageHighlights: Codable, Equatable, Sendable, Identifiable {
    /// `PageKey` of the page.
    public var page: String
    public var url: URL
    public var title: String
    public var highlights: [Highlight]
    public var modified: Date

    public var id: String { page }

    public init(page: String, url: URL, title: String, highlights: [Highlight] = [], modified: Date) {
        self.page = page
        self.url = url
        self.title = title
        self.highlights = highlights
        self.modified = modified
    }

    /// The highlights as quoted lines, for copying into a document.
    public var markdown: String {
        let quotes = highlights.map { "> " + $0.quote.exact.replacingOccurrences(of: "\n", with: " ") }
        return "## [\(title.isEmpty ? url.absoluteString : title)](\(url.absoluteString))\n\n" + quotes.joined(separator: "\n\n")
    }
}

/// Making a quote from a selection, and finding it again in a page's text.
///
/// The page script does the same thing in JavaScript on the live page; this is the reference the tests pin down
/// (and what Notes uses to check a quote still reads well). Text is compared with runs of white space collapsed,
/// since pages re-wrap.
public enum TextQuoteAnchor {
    /// How much context is kept on each side.
    public static let contextLength = 32

    /// The quote for `range` of `text`.
    public static func quote(in text: String, range: Range<String.Index>) -> TextQuote {
        let before = text[text.startIndex..<range.lowerBound].suffix(contextLength)
        let after = text[range.upperBound..<text.endIndex].prefix(contextLength)
        return TextQuote(exact: String(text[range]), prefix: String(before), suffix: String(after))
    }

    /// Where `quote` is in `text`: among all places the exact words appear, the one whose surroundings match the
    /// saved prefix and suffix best. Nil when the words aren't on the page any more.
    public static func locate(_ quote: TextQuote, in text: String) -> Range<String.Index>? {
        let exact = collapse(quote.exact)
        guard !exact.isEmpty else { return nil }
        let (flat, map) = collapseWithMap(text)
        var best: (score: Int, range: Range<Int>)?
        var searchStart = flat.startIndex
        let prefix = collapse(quote.prefix), suffix = collapse(quote.suffix)
        while let found = flat.range(of: exact, range: searchStart..<flat.endIndex) {
            let lower = flat.distance(from: flat.startIndex, to: found.lowerBound)
            let upper = flat.distance(from: flat.startIndex, to: found.upperBound)
            // The saved context is trimmed, so compare it with the page's text next to the match minus the space.
            var before = flat[flat.startIndex..<found.lowerBound]
            while before.last == " " { before = before.dropLast() }
            let after = flat[found.upperBound...].drop { $0 == " " }
            let score = commonSuffix(String(before.suffix(prefix.count)), prefix)
                + commonPrefix(String(after.prefix(suffix.count)), suffix)
            if best == nil || score > best!.score { best = (score, lower..<upper) }
            searchStart = flat.index(after: found.lowerBound)
        }
        guard let best, best.range.upperBound > 0 else { return nil }
        let start = map[best.range.lowerBound]
        let endOffset = map[best.range.upperBound - 1]
        return start..<text.index(after: endOffset)
    }

    /// Text with every run of white space turned into one space, trimmed.
    public static func collapse(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The collapsed text and, for each of its characters, where it came from in the original.
    private static func collapseWithMap(_ text: String) -> (String, [String.Index]) {
        var flat = ""
        var map: [String.Index] = []
        var lastWasSpace = true
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character.isWhitespace {
                if !lastWasSpace {
                    flat.append(" ")
                    map.append(index)
                    lastWasSpace = true
                }
            } else {
                flat.append(character)
                map.append(index)
                lastWasSpace = false
            }
            index = text.index(after: index)
        }
        return (flat, map)
    }

    private static func commonPrefix(_ a: String, _ b: String) -> Int {
        zip(a, b).prefix { $0 == $1 }.count
    }

    private static func commonSuffix(_ a: String, _ b: String) -> Int {
        zip(a.reversed(), b.reversed()).prefix { $0 == $1 }.count
    }
}

public extension NotesFile {
    /// Pages with highlights, most recently changed first.
    var pagesWithHighlights: [PageHighlights] {
        highlights.values.filter { !$0.highlights.isEmpty }.sorted { a, b in
            a.modified != b.modified ? a.modified > b.modified : a.page < b.page
        }
    }

    /// Adds a highlight to a page (the same words twice on a page are kept once).
    mutating func addHighlight(_ highlight: Highlight, page: String, url: URL, title: String, at date: Date) {
        var entry = highlights[page] ?? PageHighlights(page: page, url: url, title: title, modified: date)
        if !title.isEmpty { entry.title = title }
        entry.url = url
        guard !entry.highlights.contains(where: { $0.quote == highlight.quote }) else { return }
        entry.highlights.append(highlight)
        entry.modified = date
        highlights[page] = entry
    }

    /// Removes one highlight; a page left without any is dropped.
    mutating func removeHighlight(_ id: UUID, page: String, at date: Date) {
        guard var entry = highlights[page] else { return }
        entry.highlights.removeAll { $0.id == id }
        entry.modified = date
        highlights[page] = entry.highlights.isEmpty ? nil : entry
    }
}
