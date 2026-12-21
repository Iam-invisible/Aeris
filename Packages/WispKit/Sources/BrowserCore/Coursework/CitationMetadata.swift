import Foundation

/// What a page says about itself, as the page script reads it: `<meta>` tags, JSON-LD blocks, a visible byline and
/// date, and the title.
public struct PageMetadata: Equatable, Sendable {
    /// `name`/`property` (lowercased) → every value given for it, in page order.
    public var meta: [String: [String]]
    /// The text of each `<script type="application/ld+json">`.
    public var jsonLD: [String]
    /// A byline found on the page ("By Jane Doe"), if any.
    public var byline: String?
    /// A `<time datetime>` near the top of the article, if any.
    public var time: String?
    public var title: String
    public var url: URL

    public init(meta: [String: [String]] = [:], jsonLD: [String] = [], byline: String? = nil, time: String? = nil,
                title: String, url: URL) {
        self.meta = meta
        self.jsonLD = jsonLD
        self.byline = byline
        self.time = time
        self.title = title
        self.url = url
    }

    func first(_ names: String...) -> String? {
        for name in names {
            if let value = meta[name]?.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    func all(_ name: String) -> [String] { meta[name] ?? [] }
}

/// Builds a `CitationSource` from page metadata, trusting the most specific source first: scholarly `citation_*`
/// tags (Google Scholar's, used by journals), then JSON-LD (news and blogs), then Open Graph and plain meta tags,
/// then what's visible on the page.
public enum CitationMetadata {
    public static func source(from page: PageMetadata, accessed: Date) -> CitationSource {
        let ld = LinkedData(page.jsonLD)
        // og:title before JSON-LD's headline: some sites (Wikipedia) put a description in "headline".
        let title = page.first("citation_title", "dc.title") ?? page.first("og:title", "twitter:title") ?? ld.headline
            ?? page.title
        var authors = page.all("citation_author").compactMap(PersonName.parse)
        if authors.isEmpty { authors = page.all("dc.creator").compactMap(PersonName.parse) }
        if authors.isEmpty {
            authors = ld.authors.compactMap(PersonName.parse)
                + ld.organisations.map { PersonName(given: "", family: $0) }
        }
        if authors.isEmpty {
            authors = (page.all("author") + page.all("article:author") + page.all("parsely-author"))
                .filter { !$0.lowercased().hasPrefix("http") }.compactMap(PersonName.parse)
        }
        if authors.isEmpty, let byline = page.byline { authors = splitAuthors(byline).compactMap(PersonName.parse) }
        let siteName = page.first("og:site_name", "application-name", "citation_publisher") ?? knownSiteName(for: page.url)
            ?? ld.publisher ?? siteName(for: page.url)
        let dateText = page.first("citation_publication_date", "citation_date", "citation_online_date", "dc.date",
                                  "article:published_time", "datepublished", "date", "pubdate", "sailthru.date")
            ?? (ld.isCollaborative ? ld.dateModified : nil) ?? ld.datePublished ?? page.time
        let journal = page.first("citation_journal_title", "citation_conference_title")
        var pages: String?
        if let first = page.first("citation_firstpage") {
            pages = page.first("citation_lastpage").map { "\(first)–\($0)" } ?? first
        }
        return CitationSource(
            title: title, authors: dedupe(authors), siteName: siteName,
            publisher: page.first("citation_publisher", "dc.publisher") ?? (journal == nil ? nil : ld.publisher),
            published: dateText.flatMap(CitationDate.parse), accessed: accessed, url: canonical(page),
            journal: journal, volume: page.first("citation_volume"), issue: page.first("citation_issue"),
            pages: pages, doi: page.first("citation_doi", "dc.identifier").flatMap(doi))
    }

    /// "Jane Doe and John Roe", "Jane Doe, John Roe" → two names.
    static func splitAuthors(_ byline: String) -> [String] {
        var text = byline
        for lead in ["By ", "by ", "BY "] where text.hasPrefix(lead) { text.removeFirst(lead.count) }
        return text.replacingOccurrences(of: " and ", with: ",").replacingOccurrences(of: " & ", with: ",")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func dedupe(_ names: [PersonName]) -> [PersonName] {
        var seen = Set<String>()
        return names.filter { seen.insert(($0.given + " " + $0.family).lowercased()).inserted }
    }

    /// Sites whose name isn't in their tags the way it's cited ("Wikipedia", not "Wikimedia Foundation, Inc.").
    static func knownSiteName(for url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }
        return host == "wikipedia.org" || host.hasSuffix(".wikipedia.org") ? "Wikipedia" : nil
    }

    /// "en.wikipedia.org" → "Wikipedia"; otherwise the registrable name, capitalised ("bbc.co.uk" → "BBC").
    static func siteName(for url: URL) -> String? {
        guard var host = url.host()?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if host.hasSuffix("wikipedia.org") { return "Wikipedia" }
        let parts = host.split(separator: ".")
        guard parts.count >= 2 else { return host }
        let secondLevel: Set<String> = ["co", "com", "org", "ac", "gov", "edu", "net"]
        let name = parts.count >= 3 && secondLevel.contains(String(parts[parts.count - 2])) ? parts[parts.count - 3] : parts[parts.count - 2]
        return name.count <= 4 ? name.uppercased() : name.prefix(1).uppercased() + name.dropFirst()
    }

    static func canonical(_ page: PageMetadata) -> URL {
        if let text = page.first("citation_abstract_html_url", "citation_fulltext_html_url", "og:url"),
           let url = URL(string: text), url.host() != nil { return url }
        return LinkCleaner.clean(page.url) ?? page.url
    }

    static func doi(_ text: String) -> String? {
        guard let range = text.range(of: #"10\.\d{4,9}/\S+"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }
}

/// The parts of JSON-LD a citation needs, from any Article-like node (nested in `@graph` or not).
struct LinkedData {
    var headline: String?
    /// People, by name.
    var authors: [String] = []
    /// Authors marked as an Organization (cited as written, not "Last, F.").
    var organisations: [String] = []
    var publisher: String?
    var datePublished: String?
    var dateModified: String?
    /// Written by "contributors" (a wiki): no author is cited, and the last edit is the date.
    var isCollaborative = false

    init(_ blocks: [String]) {
        var nodes: [[String: Any]] = []
        func collect(_ value: Any) {
            if let dict = value as? [String: Any] {
                nodes.append(dict)
                if let graph = dict["@graph"] { collect(graph) }
            } else if let list = value as? [Any] {
                list.forEach(collect)
            }
        }
        for block in blocks {
            guard let data = block.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { continue }
            collect(json)
        }
        let articleTypes = ["article", "newsarticle", "blogposting", "scholarlyarticle", "report", "webpage",
                            "techarticle", "medicalwebpage", "creativework"]
        func type(of node: [String: Any]) -> String {
            ((node["@type"] as? String) ?? (node["@type"] as? [String])?.first ?? "").lowercased()
        }
        let ranked = nodes.filter { articleTypes.contains(type(of: $0)) }
            .sorted { (articleTypes.firstIndex(of: type(of: $0)) ?? 99) < (articleTypes.firstIndex(of: type(of: $1)) ?? 99) }
        guard let node = ranked.first(where: { $0["headline"] != nil || $0["author"] != nil }) ?? ranked.first else { return }
        headline = (node["headline"] as? String) ?? (node["name"] as? String)
        datePublished = node["datePublished"] as? String
        dateModified = node["dateModified"] as? String
        func names(_ value: Any?) -> [(name: String, isOrganisation: Bool)] {
            if let text = value as? String { return [(text, false)] }
            if let dict = value as? [String: Any], let name = dict["name"] as? String {
                return [(name, type(of: dict) == "organization")]
            }
            if let list = value as? [Any] { return list.flatMap(names) }
            return []
        }
        let found = names(node["author"]).filter { !$0.name.lowercased().hasPrefix("http") }
        isCollaborative = found.contains { $0.name.lowercased().contains("contributors") }
        let credited = found.filter { !$0.name.lowercased().contains("contributors") }
        authors = credited.filter { !$0.isOrganisation }.map(\.name)
        organisations = credited.filter(\.isOrganisation).map(\.name)
        publisher = names(node["publisher"]).first?.name
    }
}
