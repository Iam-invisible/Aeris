import Foundation

/// One WebKit content rule list, ready for `WKContentRuleListStore.compileContentRuleList`.
public struct ContentBlockerDocument: Sendable, Equatable {
    /// Stable name within its group, e.g. "network-0". Used in the compiled list's identifier.
    public var name: String
    public var json: String
    public var ruleCount: Int
}

/// Everything one group of filter lists turns into.
public struct ContentBlockerBuild: Sendable {
    /// WebKit rule lists: requests, site-specific hiding, and generic hiding WebKit has to do itself.
    public var documents: [ContentBlockerDocument]
    /// The rest of generic hiding, applied per page by `ShieldsCosmeticScript`.
    public var genericHiding: GenericHidingIndex
    /// Site-specific scriptlets, injected per page load.
    public var scriptlets: ScriptletIndex
    public var stats: FilterConversionStats
}

/// How much of the input became rules, for Settings and for tuning the converter.
public struct FilterConversionStats: Sendable, Equatable {
    public var filterLines = 0
    public var convertedLines = 0
    public var skipped: [FilterSkipReason: Int] = [:]
    public var ruleCount = 0

    public init() {}
}

/// Collects filters from one or more filter lists and lays them out as WebKit rule lists.
///
/// Why the layout matters: in WebKit, `ignore-previous-rules` only cancels earlier rules *in the same list*.
/// So every list carries the exceptions that apply to it, and hiding rules live apart from request rules
/// (a request exception such as `@@||site.com^` also matches the page itself and would otherwise switch off
/// element hiding there). Lists over the size cap are split, and each part repeats its exceptions.
public struct ContentBlockerListBuilder: Sendable {
    public private(set) var stats = FilterConversionStats()

    private var networkBlocks = OrderedRules()
    private var networkExceptions = OrderedRules()
    private var allowPage = OrderedRules()
    private var allowGenericHide = OrderedRules()
    private var allowElemHide = OrderedRules()

    private struct Hiding {
        var isGeneric = false
        var genericExclude: Set<String> = []
        var include: Set<String> = []
    }
    private var hiding: [String: Hiding] = [:]
    private var hidingOrder: [String] = []
    /// `#@#` exceptions by selector: on every site (`global`) or on some domains.
    private var hidingExceptions: [String: (global: Bool, domains: Set<String>)] = [:]
    private var scriptlets = ScriptletIndex()
    /// `#@#+js(…)` without domains.
    private var globalScriptletExceptions: Set<ScriptletCall> = []

    public init() {}

    /// Adds a downloaded list, following its trust and site limits (`FilterListSource`).
    public mutating func add(_ source: FilterListSource, text: String) {
        add(listText: text, trusted: source.isTrusted, onlySites: source.onlySites.map(Set.init))
    }

    /// Adds every filter in a list's text. `trusted` keeps `trusted-*` scriptlets. `onlySites` keeps just the
    /// scriptlets (and scriptlet exceptions) for those sites and their subdomains, and drops everything else.
    public mutating func add(listText: String, trusted: Bool = false, onlySites: Set<String>? = nil) {
        var conditions: [Bool] = []
        for line in listText.split(whereSeparator: \.isNewline) {
            // uBO's preprocessor ("!#if env_safari … !#endif") picks lines per platform.
            if line.hasPrefix("!#if ") {
                conditions.append(Self.evaluate(line.dropFirst(5)))
                continue
            }
            if line.hasPrefix("!#else") {
                if let last = conditions.popLast() { conditions.append(!last) }
                continue
            }
            if line.hasPrefix("!#endif") {
                _ = conditions.popLast()
                continue
            }
            if conditions.contains(false) { continue }
            if let onlySites {
                // Cheap check first: most lines aren't scriptlets.
                guard line.contains("#+js(") else { continue }
                add(Self.limit(FilterRuleParser.parse(line, allowTrusted: trusted), to: onlySites))
            } else {
                add(FilterRuleParser.parse(line, allowTrusted: trusted))
            }
        }
    }

    /// The scriptlet part of `result` that's for `sites`, or `.ignored` when nothing is.
    private static func limit(_ result: FilterParseResult, to sites: Set<String>) -> FilterParseResult {
        guard case .filters(let filters) = result else { return .ignored }
        let kept = filters.compactMap { filter -> ParsedFilter? in
            guard case .scriptlet(var scriptlet) = filter else { return nil }
            scriptlet.include = scriptlet.include.filter { name in
                sites.contains { ScriptletIndex.host(name, isWithin: $0) }
            }
            return scriptlet.include.isEmpty ? nil : .scriptlet(scriptlet)
        }
        return kept.isEmpty ? .ignored : .filters(kept)
    }

    private mutating func add(_ result: FilterParseResult) {
        switch result {
        case .ignored:
            return
        case .skipped(let reason):
            stats.filterLines += 1
            stats.skipped[reason, default: 0] += 1
        case .filters(let filters):
            stats.filterLines += 1
            stats.convertedLines += 1
            for filter in filters { add(filter) }
        }
    }

    private mutating func add(_ filter: ParsedFilter) {
        switch filter {
        case .network(let rule, .block): networkBlocks.append(rule)
        case .network(let rule, .exception): networkExceptions.append(rule)
        case .network(let rule, .allowPage): allowPage.append(rule)
        case .network(let rule, .allowGenericHide): allowGenericHide.append(rule)
        case .network(let rule, .allowElemHide): allowElemHide.append(rule)
        case .scriptlet(let filter):
            if filter.isException, filter.include.isEmpty, let call = filter.call {
                globalScriptletExceptions.insert(call)
            } else {
                scriptlets.add(filter)
            }
        case .cosmetic(let cosmetic) where cosmetic.isException:
            var exception = hidingExceptions[cosmetic.selector] ?? (false, [])
            if cosmetic.include.isEmpty { exception.global = true } else { exception.domains.formUnion(cosmetic.include) }
            hidingExceptions[cosmetic.selector] = exception
        case .cosmetic(let cosmetic):
            if hiding[cosmetic.selector] == nil { hidingOrder.append(cosmetic.selector) }
            var entry = hiding[cosmetic.selector] ?? Hiding()
            if cosmetic.include.isEmpty {
                entry.isGeneric = true
                entry.genericExclude.formUnion(cosmetic.exclude)
            } else {
                entry.include.formUnion(cosmetic.include)
            }
            hiding[cosmetic.selector] = entry
        }
    }

    /// The finished lists. `maxRulesPerList` stays under WebKit's limit (150,000) with room to spare.
    public func build(maxRulesPerList: Int = 80_000) -> ContentBlockerBuild {
        var generic: [ContentBlockerRule] = []
        var specific: [ContentBlockerRule] = []
        var index = GenericHidingIndex()
        for selector in hidingOrder {
            guard let entry = hiding[selector] else { continue }
            let exception = hidingExceptions[selector]
            if exception?.global == true { continue }
            let excepted = exception?.domains ?? []
            if entry.isGeneric {
                let excluded = entry.genericExclude.union(excepted).sorted()
                if let key = GenericHidingIndex.key(for: selector) {
                    // Most generic rules: looked up per page instead of costing every tab a big stylesheet.
                    index.add(selector, key: key, excluded: excluded.map { String($0.dropFirst()) })
                } else {
                    var rule = ContentBlockerRule(urlFilter: ".*", action: .cssDisplayNone, selector: selector)
                    rule.unlessDomain = excluded
                    generic.append(rule)
                }
                // A generic rule without exclusions already covers its site-specific copies.
                if excluded.isEmpty { continue }
            }
            for domain in entry.include.subtracting(excepted).sorted() {
                guard let filter = Self.siteDocumentFilter(domain) else { continue }
                var rule = ContentBlockerRule(urlFilter: filter, action: .cssDisplayNone, selector: selector)
                rule.resourceTypes = ["document"]
                specific.append(rule)
            }
        }

        // Never block the page itself: ad and tracking rules are for what a page loads. (Following an ad link
        // still works, as in Safari content blockers and Adblock Plus.)
        var keepTopDocument = ContentBlockerRule(urlFilter: ".*", action: .ignorePreviousRules)
        keepTopDocument.resourceTypes = ["document"]
        keepTopDocument.loadContext = [.topFrame]

        var documents: [ContentBlockerDocument] = []
        func emit(_ name: String, _ rules: [ContentBlockerRule], tail: [ContentBlockerRule]) {
            guard !rules.isEmpty else { return }
            let chunkSize = max(maxRulesPerList - tail.count, 1)
            var start = 0, part = 0
            while start < rules.count {
                let end = min(start + chunkSize, rules.count)
                let list = Array(rules[start..<end]) + tail
                documents.append(ContentBlockerDocument(name: "\(name)-\(part)", json: list.contentBlockerJSON(),
                                                        ruleCount: list.count))
                start = end
                part += 1
            }
        }
        emit("hide-generic", generic, tail: allowGenericHide.rules + allowElemHide.rules + allowPage.rules)
        emit("hide-site", specific, tail: allowElemHide.rules + allowPage.rules)
        emit("network", networkBlocks.rules, tail: networkExceptions.rules + allowPage.rules + [keepTopDocument])

        let pageExceptions = allowGenericHide.rules + allowElemHide.rules + allowPage.rules
        index.disable(on: pageExceptions.flatMap(\.ifDomain).map { String($0.dropFirst()) })
        var scriptlets = scriptlets
        scriptlets.removeEverywhere(globalScriptletExceptions)
        scriptlets.disable(on: allowPage.rules.flatMap(\.ifDomain).map { String($0.dropFirst()) })

        var stats = stats
        stats.ruleCount = documents.reduce(0) { $0 + $1.ruleCount } + index.selectorCount + scriptlets.count
        return ContentBlockerBuild(documents: documents, genericHiding: index, scriptlets: scriptlets, stats: stats)
    }

    /// Site-specific hiding matches the page's own address: `*example.com` → pages on example.com and its
    /// subdomains (frames get their own site's rules, as in uBlock Origin).
    ///
    /// Why not `url-filter: ".*"` with `if-domain`: WebKit checks every such rule on each load, and its cache for
    /// that lives in the page's process, which is new after almost every cross-site link. With EasyList's ~10,000
    /// site rules that cost ~20 ms per page load. Anchoring each rule to its site lets WebKit's URL matcher skip
    /// the rest, like the request rules (DECISIONS "Faster page loads: site hiding by address").
    static func siteDocumentFilter(_ domain: String) -> String? {
        let anySubdomain = domain.hasPrefix("*")
        let host = anySubdomain ? domain.dropFirst() : Substring(domain)
        guard !host.isEmpty,
              host.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "." || $0 == "-" }) else { return nil }
        let escaped = host.replacingOccurrences(of: ".", with: #"\."#)
        return (anySubdomain ? #"^[^:]+://+([^:/]+\.)?"# : #"^[^:]+://+"#) + escaped + "[/:]"
    }

    /// Platform conditions for uBO's `!#if`. We count as Safari; any capability we don't have is false.
    /// uBO's `!#if` expressions (`env_safari`, `!env_mobile && …`), true for what Wisp is.
    static func evaluate(_ expression: Substring) -> Bool {
        let truths: Set<String> = ["env_safari"]
        return expression.components(separatedBy: "||").contains { clause in
            clause.components(separatedBy: "&&").allSatisfy { raw in
                var token = raw.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "()")))
                let negated = token.hasPrefix("!")
                if negated { token.removeFirst() }
                return truths.contains(token) != negated
            }
        }
    }
}

/// Rules in first-seen order, without duplicates (lists overlap a lot).
private struct OrderedRules: Sendable {
    private(set) var rules: [ContentBlockerRule] = []
    private var seen: Set<ContentBlockerRule> = []

    mutating func append(_ rule: ContentBlockerRule) {
        if seen.insert(rule).inserted { rules.append(rule) }
    }
}
