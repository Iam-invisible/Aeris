import Foundation

/// One filter-list line after parsing.
public enum ParsedFilter: Hashable, Sendable {
    /// A request filter, already in WebKit form.
    case network(ContentBlockerRule, NetworkRole)
    /// An element-hiding filter. Kept separate because exceptions (`#@#`) have to be merged into the
    /// matching hiding filters before they become WebKit rules.
    case cosmetic(CosmeticFilter)
    /// A scriptlet (`example.com##+js(…)`) or scriptlet exception.
    case scriptlet(ScriptletFilter)
}

/// What a request filter does, which decides where it goes in the compiled lists (order matters in WebKit:
/// `ignore-previous-rules` only cancels rules that come before it in the same list).
public enum NetworkRole: Hashable, Sendable {
    case block
    /// `@@` request exception.
    case exception
    /// `@@…$document`: Shields are off on this page.
    case allowPage
    /// `@@…$generichide`: only site-specific hiding rules apply here.
    case allowGenericHide
    /// `@@…$elemhide`: no element hiding on this page.
    case allowElemHide
}

public struct CosmeticFilter: Hashable, Sendable {
    public var selector: String
    /// WebKit-form domains (`*example.com`). Empty = every site.
    public var include: [String]
    public var exclude: [String]
    public var isException: Bool
}

/// Why a line didn't become a rule. Counted so we can see how much of each list WebKit can express.
public enum FilterSkipReason: String, Sendable, CaseIterable, Error {
    /// Options WebKit content blockers can't express (`$csp`, `$redirect`, `$removeparam`, …).
    case unsupportedOption
    /// `/regex/` filters. WebKit's regex subset differs from JavaScript's, so we don't try.
    case regex
    /// Scriptlets we don't implement, HTML filters (`##^`), and CSS/JS injection (`#$#`, `#%#`).
    case scriptInjection
    /// Procedural cosmetic filters (`:has-text`, `:xpath`, `:upward`, …) that aren't real CSS.
    case extendedCSS
    case nonASCII
    /// Would match every request (e.g. an empty pattern with no other condition).
    case tooBroad
    /// Only wildcard domains (`google.*`) or unusable domain entries.
    case invalidDomain
    /// `$document` blocks would replace whole pages with an error, so we leave them out.
    case documentBlock
    case malformed
}

public enum FilterParseResult: Hashable, Sendable {
    /// Blank lines, comments and list headers.
    case ignored
    case skipped(FilterSkipReason)
    case filters([ParsedFilter])
}

/// Turns Adblock Plus / uBlock Origin filter syntax (what EasyList, EasyPrivacy and friends are written in)
/// into WebKit content-blocker rules. Anything WebKit can't express is skipped rather than approximated
/// loosely, because a wrong rule breaks sites and an invalid regex fails the whole list's compile.
public enum FilterRuleParser {
    /// `allowTrusted`: the line is from a trusted list, so `trusted-*` scriptlets are kept.
    public static func parse(_ rawLine: Substring, allowTrusted: Bool = false) -> FilterParseResult {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("!") || line.hasPrefix("[") { return .ignored }
        if let cosmetic = parseCosmetic(line, allowTrusted: allowTrusted) { return cosmetic }
        return parseNetwork(line)
    }

    // MARK: Cosmetic filters

    private static let cosmeticMarkers: [(marker: String, exception: Bool, extended: Bool, supported: Bool)] = [
        ("#@?#", true, true, true), ("#@$#", true, false, false), ("#@%#", true, false, false), ("#@#", true, false, true),
        ("#?#", false, true, true), ("#$?#", false, false, false), ("#$#", false, false, false), ("#%#", false, false, false),
        ("##", false, false, true),
    ]

    /// Returns nil if the line isn't a cosmetic filter at all.
    private static func parseCosmetic(_ line: String, allowTrusted: Bool) -> FilterParseResult? {
        guard let hash = line.firstIndex(of: "#") else { return nil }
        var searchStart = hash
        while let index = line[searchStart...].firstIndex(of: "#") {
            let rest = line[index...]
            for entry in cosmeticMarkers where rest.hasPrefix(entry.marker) {
                let domainPart = line[..<index]
                // A network filter can contain "#" in its URL; real cosmetic domain lists are plain names.
                if domainPart.contains(where: { "/|^$=?&@".contains($0) }) { return nil }
                guard entry.supported else { return .skipped(.scriptInjection) }
                var selector = String(rest.dropFirst(entry.marker.count)).trimmingCharacters(in: .whitespaces)
                if entry.extended { selector = selector.replacingOccurrences(of: ":-abp-has(", with: ":has(") }
                return cosmetic(selector: selector, domains: domainPart, isException: entry.exception,
                                allowTrusted: allowTrusted)
            }
            searchStart = line.index(after: index)
        }
        return nil
    }

    private static func cosmetic(selector: String, domains: Substring, isException: Bool,
                                 allowTrusted: Bool) -> FilterParseResult {
        if selector.isEmpty { return .skipped(.malformed) }
        if selector.hasPrefix("+js(") {
            return scriptlet(selector, domains: domains, isException: isException, allowTrusted: allowTrusted)
        }
        if selector.hasPrefix("^") { return .skipped(.scriptInjection) }
        if let problem = selectorProblem(selector) { return .skipped(problem) }
        var include: [String] = [], exclude: [String] = []
        var droppedPositive = false
        for entry in domains.split(separator: ",") where entry != "*" {
            let negated = entry.hasPrefix("~")
            if let domain = webKitDomain(negated ? entry.dropFirst() : entry) {
                if negated { exclude.append(domain) } else { include.append(domain) }
            } else if !negated {
                droppedPositive = true
            }
        }
        // "google.*##x" alone would otherwise turn into a rule for every site.
        if include.isEmpty, droppedPositive { return .skipped(.invalidDomain) }
        return .filters([.cosmetic(CosmeticFilter(selector: selector, include: include, exclude: exclude,
                                                   isException: isException))])
    }

    private static func scriptlet(_ text: String, domains: Substring, isException: Bool,
                                  allowTrusted: Bool) -> FilterParseResult {
        guard text.hasSuffix(")") else { return .skipped(.malformed) }
        let call = ScriptletCall.parse(text.dropFirst(4).dropLast())
        if let call, !ScriptletCall.supportedNames.contains(call.name) { return .skipped(.scriptInjection) }
        // Exceptions only turn scriptlets off, so any list may have them.
        if let call, call.isTrusted, !isException, !allowTrusted { return .skipped(.scriptInjection) }
        var include: [String] = [], exclude: [String] = []
        for entry in domains.split(separator: ",") where entry != "*" {
            let negated = entry.hasPrefix("~")
            var name = (negated ? entry.dropFirst() : entry).lowercased()
            let entity = name.hasSuffix(".*")
            if entity { name.removeLast(2) }
            guard webKitDomain(Substring(name)) != nil else { continue }
            if entity { name += ".*" }
            if negated { exclude.append(name) } else { include.append(name) }
        }
        // Scriptlets for every site, and "turn all scriptlets off everywhere", are left out: too broad.
        if include.isEmpty, !(isException && call != nil) { return .skipped(.tooBroad) }
        return .filters([.scriptlet(ScriptletFilter(call: call, include: include, exclude: exclude,
                                                    isException: isException))])
    }

    /// uBO/AdGuard procedural operators and other non-CSS syntax. Native `:has()` is fine in WebKit.
    private static let proceduralOperators = [
        ":has-text(", ":contains(", ":xpath(", ":style(", ":remove(", ":upward(", ":matches-css", ":min-text-length(",
        ":watch-attr(", ":others(", ":if(", ":if-not(", ":matches-path(", ":nth-ancestor(", ":matches-attr(",
        ":matches-prop(", ":matches-media(", ":remove-attr(", ":remove-class(", ":shadow", ":properties(", ":-abp-",
        ":-ext-",
    ]

    private static func selectorProblem(_ selector: String) -> FilterSkipReason? {
        if proceduralOperators.contains(where: { selector.contains($0) }) { return .extendedCSS }
        if selector.contains(" {") || selector.hasSuffix("}") { return .extendedCSS }
        // A rule with unbalanced brackets or quotes is a typo or unsupported syntax; WebKit would drop it anyway.
        var parens = 0, brackets = 0
        var quote: Character?
        for character in selector {
            if let open = quote {
                if character == open { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "(": parens += 1
            case ")": parens -= 1
            case "[": brackets += 1
            case "]": brackets -= 1
            default: break
            }
            if parens < 0 || brackets < 0 { return .malformed }
        }
        return parens == 0 && brackets == 0 && quote == nil ? nil : .malformed
    }

    // MARK: Network filters

    private static func parseNetwork(_ line: String) -> FilterParseResult {
        var text = Substring(line)
        let isException = text.hasPrefix("@@")
        if isException { text = text.dropFirst(2) }

        var pattern = text
        var optionText: Substring?
        if let dollar = text.lastIndex(of: "$") {
            let candidate = text[text.index(after: dollar)...]
            // Options start with a name ("script", "~third-party", "domain=…"). Anything else is part of a regex.
            if let first = candidate.first, first.isLetter || first == "~" || first == "_" {
                pattern = text[..<dollar]
                optionText = candidate
            }
        }
        if pattern.count > 1, pattern.hasPrefix("/"), pattern.hasSuffix("/") { return .skipped(.regex) }
        guard pattern.allSatisfy(\.isASCII) else { return .skipped(.nonASCII) }

        var options = NetworkOptions()
        if let optionText {
            switch NetworkOptions.parse(optionText, isException: isException) {
            case .success(let parsed): options = parsed
            case .failure(let reason): return .skipped(reason)
            }
        }

        // Page-level exceptions ($document, $generichide, $elemhide) apply to the page's domain.
        if isException, let pageRole = options.pageRole {
            guard let domain = plainDomain(pattern) else { return .skipped(.unsupportedOption) }
            var rule = ContentBlockerRule(urlFilter: ".*", action: .ignorePreviousRules)
            rule.ifDomain = [domain]
            return .filters([.network(rule, pageRole)])
        }
        if options.pageRole != nil { return .skipped(.documentBlock) }

        guard let urlFilter = urlFilter(from: pattern) else { return .skipped(.malformed) }
        if urlFilter == ".*", options.ifDomain.isEmpty, options.unlessDomain.isEmpty, options.types.isEmpty,
           options.loadType == nil {
            return .skipped(.tooBroad)
        }

        let action: ContentBlockerRule.ActionType = isException ? .ignorePreviousRules : .block
        let role: NetworkRole = isException ? .exception : .block
        var base = ContentBlockerRule(urlFilter: urlFilter, action: action)
        base.caseSensitive = options.matchCase
        base.loadType = options.loadType

        var rules: [ContentBlockerRule] = []
        if options.subdocument {
            if !options.types.isEmpty {
                var rule = base
                rule.resourceTypes = options.types
                rules.append(rule)
            }
            // Frames are "document" loads in a child frame. That condition would also restrict the other
            // types to frames, so frames get their own rule.
            var frame = base
            frame.resourceTypes = ["document"]
            frame.loadContext = [.childFrame]
            rules.append(frame)
        } else {
            var rule = base
            rule.resourceTypes = options.types
            rules.append(rule)
        }

        var result: [ParsedFilter] = []
        for var rule in rules {
            if !options.ifDomain.isEmpty {
                rule.ifDomain = options.ifDomain
                result.append(.network(rule, role))
                if !options.unlessDomain.isEmpty, !isException {
                    // WebKit can't combine if-domain and unless-domain, so carve the exclusions out with an
                    // exception (it may also let through other filters' matches on those subdomains, which is
                    // the safe direction).
                    var carveOut = rule
                    carveOut.action = .ignorePreviousRules
                    carveOut.ifDomain = options.unlessDomain
                    result.append(.network(carveOut, .exception))
                }
            } else {
                rule.unlessDomain = options.unlessDomain
                result.append(.network(rule, role))
            }
        }
        return .filters(result)
    }

    /// `||example.com^` (optionally without the `^`) → `*example.com`, for page-level exceptions.
    private static func plainDomain(_ pattern: Substring) -> String? {
        guard pattern.hasPrefix("||") else { return nil }
        var host = pattern.dropFirst(2)
        if host.hasSuffix("^") { host = host.dropLast() }
        if host.hasSuffix("/") { host = host.dropLast() }
        return webKitDomain(host)
    }

    /// ABP pattern → WebKit regex. Returns nil for patterns we can't translate exactly.
    static func urlFilter(from rawPattern: Substring) -> String? {
        var pattern = rawPattern
        var out = ""
        var inHost = false
        if pattern.hasPrefix("||") {
            pattern = pattern.dropFirst(2)
            // Scheme, then any subdomains. The host must start at a label boundary.
            out = #"^[^:]+://+([^:/]+\.)?"#
            inHost = true
        } else if pattern.hasPrefix("|") {
            pattern = pattern.dropFirst()
            out = "^"
        } else {
            while pattern.hasPrefix("*") { pattern = pattern.dropFirst() }
        }
        var endAnchor = false
        if pattern.hasSuffix("|") {
            pattern = pattern.dropLast()
            endAnchor = true
        } else {
            while pattern.hasSuffix("*") { pattern = pattern.dropLast() }
        }
        if pattern.contains("|") { return nil }
        if pattern.isEmpty, out.isEmpty { return ".*" }
        if pattern.isEmpty, inHost { return nil }

        let characters = Array(pattern)
        for (i, character) in characters.enumerated() {
            let isLast = i == characters.count - 1
            switch character {
            case "*":
                out += ".*"
                inHost = false
            case "^":
                if inHost {
                    // URLs always have "/" or ":port" right after the host.
                    out += "[/:]"
                } else if isLast, endAnchor {
                    // "^|": at most one separator, then the end of the URL.
                    out += "[^a-zA-Z0-9_.%-]?"
                } else if isLast {
                    // A separator or the end of the URL. WebKit has no "|", so: optionally a separator and the rest.
                    out += "([^a-zA-Z0-9_.%-].*)?$"
                } else {
                    out += "[^a-zA-Z0-9_.%-]"
                }
                inHost = false
            case ".", "+", "?", "$", "(", ")", "[", "]", "{", "}", "\\":
                out += "\\" + String(character)
            default:
                if inHost, character == "/" || character == ":" { inHost = false }
                out.append(character)
            }
        }
        if endAnchor { out += "$" }
        return out
    }

    /// A filter-list domain → WebKit `if-domain` form, or nil if WebKit can't express it.
    static func webKitDomain(_ raw: Substring) -> String? {
        let domain = raw.lowercased()
        guard !domain.isEmpty, !domain.hasPrefix("."), !domain.hasSuffix("."),
              domain.allSatisfy({ ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "." || $0 == "-" })
        else { return nil }
        return "*" + domain
    }
}

/// The `$…` part of a request filter.
struct NetworkOptions {
    var types: [String] = []
    /// `$subdocument`: frames, which WebKit models as `document` loads in a child frame.
    var subdocument = false
    var loadType: ContentBlockerRule.LoadType?
    var ifDomain: [String] = []
    var unlessDomain: [String] = []
    var matchCase = false
    var pageRole: NetworkRole?

    private static let typeMap: [String: String] = [
        "script": "script", "image": "image", "stylesheet": "style-sheet", "css": "style-sheet", "font": "font",
        "media": "media", "xmlhttprequest": "fetch", "xhr": "fetch", "websocket": "websocket", "ping": "ping",
        "beacon": "ping", "other": "other", "object": "other", "object-subrequest": "other", "popup": "popup",
    ]
    /// Every subresource type, for inverted options like `$~script`.
    private static let allTypes = ["script", "image", "style-sheet", "font", "media", "fetch", "websocket", "ping",
                                   "other", "svg-document"]
    /// Options that don't change what we'd block, so they're safe to drop.
    private static let ignorable: Set<String> = ["important", "all", "match-case", "strict1p", "strict3p"]

    static func parse(_ text: Substring, isException: Bool) -> Result<NetworkOptions, FilterSkipReason> {
        var options = NetworkOptions()
        var negatedTypes: [String] = []
        var negatedSubdocument = false
        for part in text.split(separator: ",") {
            let negated = part.hasPrefix("~")
            let body = negated ? part.dropFirst() : part
            let name: Substring
            let value: Substring?
            if let eq = body.firstIndex(of: "=") {
                name = body[..<eq]
                value = body[body.index(after: eq)...]
            } else {
                name = body
                value = nil
            }
            switch name {
            case "third-party", "3p":
                options.loadType = negated ? .firstParty : .thirdParty
            case "first-party", "1p":
                options.loadType = negated ? .thirdParty : .firstParty
            case "domain", "from":
                guard let value, !negated else { return .failure(.malformed) }
                var sawPositive = false
                for entry in value.split(separator: "|") {
                    let excluded = entry.hasPrefix("~")
                    if !excluded { sawPositive = true }
                    guard let domain = FilterRuleParser.webKitDomain(excluded ? entry.dropFirst() : entry) else { continue }
                    if excluded { options.unlessDomain.append(domain) } else { options.ifDomain.append(domain) }
                }
                // Every positive domain was unusable: applying the rule everywhere would be far too broad.
                if sawPositive, options.ifDomain.isEmpty { return .failure(.invalidDomain) }
                if !sawPositive, options.unlessDomain.isEmpty { return .failure(.invalidDomain) }
            case "match-case":
                options.matchCase = !negated
            case "subdocument", "frame":
                if negated { negatedSubdocument = true } else { options.subdocument = true }
            case "document", "doc":
                if negated { continue }
                options.pageRole = .allowPage
            case "generichide", "ghide":
                guard isException else { return .failure(.unsupportedOption) }
                options.pageRole = .allowGenericHide
            case "elemhide", "ehide":
                guard isException else { return .failure(.unsupportedOption) }
                options.pageRole = .allowElemHide
            default:
                if let type = typeMap[String(name)] {
                    if negated { negatedTypes.append(type) } else { options.types.append(type) }
                } else if ignorable.contains(String(name)) {
                    continue
                } else {
                    return .failure(.unsupportedOption)
                }
            }
        }
        // Only inverted types ("$~script"): everything else, frames included unless "~subdocument".
        if !negatedTypes.isEmpty || negatedSubdocument, options.types.isEmpty, !options.subdocument {
            options.types = allTypes.filter { !negatedTypes.contains($0) }
            options.subdocument = !negatedSubdocument
        }
        // Keep a stable order so identical filters dedupe.
        options.types = Array(Set(options.types)).sorted()
        return .success(options)
    }
}
