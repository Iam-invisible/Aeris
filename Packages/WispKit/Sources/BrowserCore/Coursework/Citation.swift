import Foundation

/// The citation styles students are asked for most.
public enum CitationStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case apa, mla, chicago

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .apa: "APA"
        case .mla: "MLA"
        case .chicago: "Chicago"
        }
    }
}

/// A person's name split for citing ("Doe, J. A." needs to know which part is the family name).
public struct PersonName: Codable, Equatable, Sendable {
    public var given: String
    public var family: String

    public init(given: String, family: String) {
        self.given = given
        self.family = family
    }

    /// Reads "Jane Q. Doe", "Doe, Jane Q." or "By Jane Doe". Organisations ("The New York Times") are kept whole as
    /// the family name.
    public static func parse(_ raw: String) -> PersonName? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters.subtracting(["."])))
        for lead in ["by ", "By ", "BY ", "written by ", "Written by "] where text.hasPrefix(lead) {
            text = String(text.dropFirst(lead.count)).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty, text.count < 80, !text.contains("@"), !text.lowercased().hasPrefix("http") else { return nil }
        if let comma = text.firstIndex(of: ",") {
            let family = text[..<comma].trimmingCharacters(in: .whitespaces)
            let given = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            return family.isEmpty ? nil : PersonName(given: given, family: family)
        }
        let words = text.split(separator: " ").map(String.init)
        if words.count == 1 || words.count > 4 || looksLikeOrganisation(text) { return PersonName(given: "", family: text) }
        return PersonName(given: words.dropLast().joined(separator: " "), family: words.last!)
    }

    private static func looksLikeOrganisation(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["the ", "staff", "team", "editors", "news", "university", "institute", "association", "inc", "ltd",
                "foundation", "department", "society", "organization", "organisation", "press", "agency", "group"]
            .contains { lower.hasPrefix($0) || lower.contains(" " + $0) }
    }

    public var isOrganisation: Bool { given.isEmpty }

    /// "J. Q."
    public var initials: String {
        given.split(whereSeparator: { $0 == " " || $0 == "-" }).compactMap(\.first).map { "\($0)." }.joined(separator: " ")
    }

    /// "Doe, J. Q." (APA)
    var apa: String { isOrganisation ? family : initials.isEmpty ? family : "\(family), \(initials)" }
    /// "Doe, Jane Q." (MLA and Chicago, first author)
    var inverted: String { isOrganisation ? family : "\(family), \(given)" }
    /// "Jane Q. Doe" (MLA and Chicago, later authors)
    var natural: String { isOrganisation ? family : "\(given) \(family)" }
}

/// A date as precise as the page gives it (some only give a year).
public struct CitationDate: Codable, Equatable, Sendable {
    public var year: Int
    public var month: Int?
    public var day: Int?

    public init(year: Int, month: Int? = nil, day: Int? = nil) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .init(identifier: .gregorian)) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month, day: parts.day)
    }

    /// Reads "2024-03-05", "2024-03-05T10:00:00Z", "2024/3/5", "March 5, 2024", "5 March 2024" or "2024".
    public static func parse(_ raw: String) -> CitationDate? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = text.split(whereSeparator: { !$0.isNumber }).map(String.init)
        if let first = digits.first, first.count == 4, let year = Int(first), (1400...2200).contains(year) {
            let month = digits.count > 1 ? Int(digits[1]).flatMap { (1...12).contains($0) ? $0 : nil } : nil
            let day = month != nil && digits.count > 2 ? Int(digits[2]).flatMap { (1...31).contains($0) ? $0 : nil } : nil
            return CitationDate(year: year, month: month, day: day)
        }
        let words = text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard let month = words.lazy.compactMap({ MonthName.number(of: $0) }).first,
              let year = words.compactMap({ Int($0) }).first(where: { (1400...2200).contains($0) }) else { return nil }
        let day = words.compactMap { Int($0) }.first { (1...31).contains($0) }
        return CitationDate(year: year, month: month, day: day)
    }
}

/// Everything a citation can be built from, read from a page's metadata.
public struct CitationSource: Codable, Equatable, Sendable {
    public var title: String
    public var authors: [PersonName]
    /// The website or newspaper ("The Guardian").
    public var siteName: String?
    public var publisher: String?
    public var published: CitationDate?
    public var accessed: Date
    public var url: URL
    /// For journal articles.
    public var journal: String?
    public var volume: String?
    public var issue: String?
    public var pages: String?
    public var doi: String?

    public init(title: String, authors: [PersonName] = [], siteName: String? = nil, publisher: String? = nil,
                published: CitationDate? = nil, accessed: Date, url: URL, journal: String? = nil, volume: String? = nil,
                issue: String? = nil, pages: String? = nil, doi: String? = nil) {
        self.title = title
        self.authors = authors
        self.siteName = siteName
        self.publisher = publisher
        self.published = published
        self.accessed = accessed
        self.url = url
        self.journal = journal
        self.volume = volume
        self.issue = issue
        self.pages = pages
        self.doi = doi
    }

    /// The link to cite: the DOI when there is one.
    public var link: String {
        if let doi, !doi.isEmpty { return doi.lowercased().hasPrefix("http") ? doi : "https://doi.org/\(doi)" }
        return url.absoluteString
    }
}

/// A formatted citation: plain text, and HTML with the right parts in italics (for pasting into a document).
public struct CitationText: Equatable, Sendable {
    public var plain: String
    public var html: String
    /// The parts in order, with the ones set in italics marked.
    public var runs: [(text: String, italic: Bool)]

    public static func == (a: CitationText, b: CitationText) -> Bool { a.plain == b.plain && a.html == b.html }
}

/// Formats a source in APA (7th), MLA (9th) or Chicago (17th, bibliography) style.
///
/// Why our own formatter: the three styles' web-page rules are short and fixed, and doing it on the Mac means no
/// page you read is sent to a citation service.
public enum CitationFormatter {
    public static func format(_ source: CitationSource, style: CitationStyle,
                              calendar: Calendar = .init(identifier: .gregorian)) -> CitationText {
        var runs: [(String, Bool)] = []
        func add(_ text: String, italic: Bool = false) { if !text.isEmpty { runs.append((text, italic)) } }
        let title = cleanTitle(source.title, siteName: source.siteName)
        let site = source.siteName.flatMap { $0.isEmpty ? nil : $0 }
        let isArticle = source.journal?.isEmpty == false

        switch style {
        case .apa:
            let authors = apaAuthors(source.authors)
            let date = apaDate(source.published)
            if authors.isEmpty {
                // No author: the title moves to the front.
                add(title, italic: !isArticle)
                add(". \(date). ")
            } else {
                add(authors + (authors.hasSuffix(".") ? "" : ".") + " \(date). ")
                add(title, italic: !isArticle)
                add(". ")
            }
            if isArticle, let journal = source.journal {
                add(journal, italic: true)
                if let volume = source.volume {
                    add(", ")
                    add(volume, italic: true)
                    if let issue = source.issue { add("(\(issue))") }
                }
                if let pages = source.pages { add(", \(pages)") }
                add(". ")
            } else if let site, site != authors.trimmingCharacters(in: .punctuationCharacters) {
                add(site.hasSuffix(".") ? "\(site) " : "\(site). ")
            }
            add(source.link)

        case .mla:
            let authors = mlaAuthors(source.authors)
            if !authors.isEmpty { add(authors.hasSuffix(".") ? authors + " " : authors + ". ") }
            add("\u{201C}\(title).\u{201D} ")
            let container = source.journal ?? site
            if let container {
                add(container, italic: true)
                add(", ")
            }
            if isArticle {
                if let volume = source.volume { add("vol. \(volume), ") }
                if let issue = source.issue { add("no. \(issue), ") }
            } else if let publisher = source.publisher, publisher != container {
                add("\(publisher), ")
            }
            if let published = source.published { add(mlaDate(published) + ", ") }
            if isArticle, let pages = source.pages { add("pp. \(pages), ") }
            add(mlaLink(source.link) + ".")
            if source.published == nil {
                add(" Accessed \(mlaDate(CitationDate(source.accessed, calendar: calendar))).")
            }

        case .chicago:
            let authors = chicagoAuthors(source.authors)
            if !authors.isEmpty { add(authors.hasSuffix(".") ? authors + " " : authors + ". ") }
            add("\u{201C}\(title).\u{201D} ")
            if isArticle, let journal = source.journal {
                add(journal, italic: true)
                if let volume = source.volume { add(" \(volume)") }
                if let issue = source.issue { add(", no. \(issue)") }
                if let published = source.published { add(" (\(chicagoDate(published)))") }
                if let pages = source.pages { add(": \(pages)") }
                add(". ")
            } else {
                if let site { add(site.hasSuffix(".") ? "\(site) " : "\(site). ") }
                if let published = source.published {
                    add("\(chicagoDate(published)). ")
                } else {
                    add("Accessed \(chicagoDate(CitationDate(source.accessed, calendar: calendar))). ")
                }
            }
            add(source.link + ".")
        }

        let plain = runs.map(\.0).joined()
        let html = runs.map { $0.1 ? "<i>\(escape($0.0))</i>" : escape($0.0) }.joined()
        return CitationText(plain: plain, html: html, runs: runs.map { (text: $0.0, italic: $0.1) })
    }

    // MARK: Authors

    static func apaAuthors(_ authors: [PersonName]) -> String {
        let names = authors.prefix(20).map(\.apa)
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]), & \(names[1])"
        default: return names.dropLast().joined(separator: ", ") + ", & " + names.last!
        }
    }

    static func mlaAuthors(_ authors: [PersonName]) -> String {
        switch authors.count {
        case 0: return ""
        case 1: return authors[0].inverted
        case 2: return "\(authors[0].inverted), and \(authors[1].natural)"
        default: return "\(authors[0].inverted), et al."
        }
    }

    static func chicagoAuthors(_ authors: [PersonName]) -> String {
        switch authors.count {
        case 0: return ""
        case 1: return authors[0].inverted
        case 2...10:
            let rest = authors.dropFirst().map(\.natural)
            return authors[0].inverted + (rest.count == 1 ? ", and " : ", ") + (rest.count == 1 ? rest[0]
                : rest.dropLast().joined(separator: ", ") + ", and " + rest.last!)
        default:
            return authors.prefix(7).enumerated().map { $0.offset == 0 ? $0.element.inverted : $0.element.natural }
                .joined(separator: ", ") + ", et al."
        }
    }

    // MARK: Dates

    static func apaDate(_ date: CitationDate?) -> String {
        guard let date else { return "(n.d.)" }
        guard let month = date.month else { return "(\(date.year))" }
        let name = MonthName.full[month - 1]
        return date.day.map { "(\(date.year), \(name) \($0))" } ?? "(\(date.year), \(name))"
    }

    static func mlaDate(_ date: CitationDate) -> String {
        guard let month = date.month else { return "\(date.year)" }
        let name = MonthName.mla[month - 1]
        return date.day.map { "\($0) \(name) \(date.year)" } ?? "\(name) \(date.year)"
    }

    static func chicagoDate(_ date: CitationDate) -> String {
        guard let month = date.month else { return "\(date.year)" }
        let name = MonthName.full[month - 1]
        return date.day.map { "\(name) \($0), \(date.year)" } ?? "\(name) \(date.year)"
    }

    // MARK: Text

    /// The page title without the site's name tacked on ("Photosynthesis - Wikipedia" → "Photosynthesis").
    static func cleanTitle(_ title: String, siteName: String?) -> String {
        var text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in [" | ", " - ", " – ", " — ", " · ", " :: "] {
            guard let range = text.range(of: separator, options: .backwards) else { continue }
            let tail = text[range.upperBound...].trimmingCharacters(in: .whitespaces)
            let isSite = siteName.map { tail.caseInsensitiveCompare($0) == .orderedSame
                || $0.lowercased().contains(tail.lowercased()) || tail.lowercased().contains($0.lowercased()) } ?? false
            if isSite || (siteName == nil && tail.split(separator: " ").count <= 3 && text[..<range.lowerBound].count > 12) {
                text = String(text[..<range.lowerBound])
                break
            }
        }
        while let last = text.last, ".".contains(last) { text.removeLast() }
        return text
    }

    static func mlaLink(_ link: String) -> String {
        if link.hasPrefix("https://doi.org/") { return link }
        var text = link
        for prefix in ["https://", "http://"] where text.hasPrefix(prefix) { text.removeFirst(prefix.count) }
        if text.hasSuffix("/") { text.removeLast() }
        return text
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}

/// English month names in the forms the styles use.
enum MonthName {
    static let full = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                       "October", "November", "December"]
    static let mla = ["Jan.", "Feb.", "Mar.", "Apr.", "May", "June", "July", "Aug.", "Sept.", "Oct.", "Nov.", "Dec."]

    /// 1…12 for "march", "mar", "mar." or "sept"; nil otherwise.
    static func number(of word: String) -> Int? {
        let lower = word.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard lower.count >= 3 else { return nil }
        if lower == "sept" { return 9 }
        return full.firstIndex { $0.lowercased() == lower || ($0.lowercased().hasPrefix(lower) && lower.count == 3) }
            .map { $0 + 1 }
    }
}
