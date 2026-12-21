import Foundation

/// Generic element-hiding rules ("##.ad-banner" — hide on every site), indexed by the class or id each
/// selector starts with.
///
/// Why: as a WebKit content-blocker list, ~14k generic selectors become a stylesheet that every tab's web
/// process parses and keeps, costing ~5 MB per tab per list. Instead, a small script in each page reports
/// which classes and ids the page actually uses, and gets back only the few selectors that could match
/// (uBlock Origin's approach). The index lives once, in the app.
public struct GenericHidingIndex: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var selector: String
        /// Sites (hosts without "www.", covering subdomains) where this selector must not apply.
        public var excluded: [String]?

        public init(selector: String, excluded: [String]? = nil) {
            self.selector = selector
            self.excluded = excluded
        }
    }

    /// Selectors that are just "#id" or ".class" and apply everywhere (about 95% of them). A set of short
    /// strings is several times smaller in memory than an entry per selector.
    public private(set) var plain: Set<String> = []
    /// Everything else, keyed by the "#id" or ".class" the selector starts with.
    public private(set) var entries: [String: [Entry]] = [:]
    /// Sites where generic hiding is off (`$generichide`, `$elemhide` and `$document` exceptions).
    public private(set) var disabledSites: Set<String> = []

    public init() {}

    public var selectorCount: Int { plain.count + entries.values.reduce(0) { $0 + $1.count } }
    public var isEmpty: Bool { plain.isEmpty && entries.isEmpty }

    /// The "#id" or ".class" a selector starts with, if it's one plain token we can look up. Escaped or
    /// attribute-first selectors return nil and stay in WebKit's list.
    public static func key(for selector: String) -> String? {
        guard let first = selector.first, first == "#" || first == "." else { return nil }
        var end = selector.index(after: selector.startIndex)
        while end < selector.endIndex, selector[end].isASCII,
              selector[end].isLetter || selector[end].isNumber || selector[end] == "-" || selector[end] == "_" {
            end = selector.index(after: end)
        }
        guard end > selector.index(after: selector.startIndex) else { return nil }
        if end < selector.endIndex, selector[end] == "\\" { return nil }
        return String(selector[..<end])
    }

    mutating func add(_ selector: String, key: String, excluded: [String]) {
        if selector == key, excluded.isEmpty {
            plain.insert(selector)
        } else {
            entries[key, default: []].append(Entry(selector: selector, excluded: excluded.isEmpty ? nil : excluded))
        }
    }

    mutating func disable(on sites: [String]) {
        disabledSites.formUnion(sites)
    }

    /// Combines indexes from several groups (ads and cookie banners).
    public mutating func merge(_ other: GenericHidingIndex) {
        plain.formUnion(other.plain)
        for (key, list) in other.entries { entries[key, default: []].append(contentsOf: list) }
        disabledSites.formUnion(other.disabledSites)
    }

    /// CSS hiding everything matching `tokens` ("#id" / ".class" seen on the page) on `url`'s site.
    /// One rule per selector, so a selector WebKit doesn't understand can't take others down with it.
    public func css(for tokens: some Sequence<String>, on url: URL?) -> String {
        if ShieldsSite.matches(url, anyOf: disabledSites) { return "" }
        var css = ""
        for token in tokens {
            if plain.contains(token) { css += token + "{display:none!important}\n" }
            guard let list = entries[token] else { continue }
            for entry in list {
                if let excluded = entry.excluded, ShieldsSite.matches(url, anyOf: Set(excluded)) { continue }
                css += entry.selector + "{display:none!important}\n"
            }
        }
        return css
    }
}
