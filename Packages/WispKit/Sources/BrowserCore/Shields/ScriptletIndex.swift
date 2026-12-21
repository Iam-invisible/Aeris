import Foundation

/// One scriptlet to run on a page: a small, named script from our own library that defuses a specific
/// anti-adblock or ad-recovery trick (uBlock Origin's `example.com##+js(set-constant, adBlocked, false)`).
public struct ScriptletCall: Codable, Hashable, Sendable {
    /// Canonical name (aliases resolved, ".js" removed).
    public var name: String
    public var args: [String]

    public init(name: String, args: [String]) {
        self.name = name
        self.args = args
    }

    /// Scriptlets we implement (in `ShieldsScriptlets`, WebEngine). Others are skipped when converting.
    /// The library is our own code, written from the filter syntax's documented behavior: uBlock Origin's
    /// scriptlet sources are GPLv3 and aren't used (see DECISIONS.md).
    public static let supportedNames: Set<String> = [
        "abort-current-script", "abort-current-inline-script", "abort-on-property-read", "abort-on-property-write",
        "abort-on-stack-trace", "addEventListener-defuser", "json-prune", "nano-setInterval-booster",
        "nano-setTimeout-booster", "noeval", "noeval-if", "no-fetch-if", "no-xhr-if", "no-setInterval-if",
        "no-setTimeout-if", "no-window-open-if", "no-requestAnimationFrame-if", "nowebrtc", "remove-attr",
        "remove-class", "remove-cookie", "remove-node-text", "set-constant", "set-cookie", "set-local-storage-item",
        "set-session-storage-item", "href-sanitizer", "adblock-defuser", "window.name-defuser",
        "disable-newtab-links",
        // Fetch/XHR response editing and the rest of what YouTube's rules use.
        "json-prune-fetch-response", "json-prune-xhr-response", "json-edit-fetch-response",
        "trusted-replace-fetch-response", "trusted-replace-xhr-response", "trusted-replace-node-text",
        "trusted-edit-inbound-object", "trusted-prevent-dom-bypass",
    ]

    /// `trusted-*` scriptlets can rewrite page code and data, so they only run from lists we trust
    /// (`FilterListSource.isTrusted`: uBlock Origin's own), like in uBlock Origin.
    public var isTrusted: Bool { name.hasPrefix("trusted-") }

    /// Short and old names used in the lists.
    static let aliases: [String: String] = [
        "acs": "abort-current-script", "acis": "abort-current-inline-script", "aopr": "abort-on-property-read",
        "aopw": "abort-on-property-write", "aost": "abort-on-stack-trace", "aeld": "addEventListener-defuser",
        "prevent-addEventListener": "addEventListener-defuser", "nano-sib": "nano-setInterval-booster",
        "nano-stb": "nano-setTimeout-booster", "prevent-eval-if": "noeval-if", "prevent-fetch": "no-fetch-if",
        "prevent-xhr": "no-xhr-if", "nosiif": "no-setInterval-if", "prevent-setInterval": "no-setInterval-if",
        "setInterval-defuser": "no-setInterval-if", "nostif": "no-setTimeout-if",
        "prevent-setTimeout": "no-setTimeout-if", "setTimeout-defuser": "no-setTimeout-if",
        "nowoif": "no-window-open-if", "prevent-window-open": "no-window-open-if",
        "window.open-defuser": "no-window-open-if", "norafif": "no-requestAnimationFrame-if",
        "prevent-requestAnimationFrame": "no-requestAnimationFrame-if", "ra": "remove-attr", "rc": "remove-class",
        "cookie-remover": "remove-cookie", "rmnt": "remove-node-text", "set": "set-constant",
        "nobab": "adblock-defuser", "bab-defuser": "adblock-defuser", "nofab": "adblock-defuser",
        "fuckadblock.js-3.2.0": "adblock-defuser",
        "trusted-rpfr": "trusted-replace-fetch-response", "trusted-rpnt": "trusted-replace-node-text",
        "replace-node-text": "trusted-replace-node-text", "rpnt": "trusted-replace-node-text",
    ]

    public static func canonicalName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespaces)
        if name.hasSuffix(".js"), aliases[name] == nil { name.removeLast(3) }
        return aliases[name] ?? name
    }

    /// Parses the inside of `+js(…)`: comma-separated, with `\,` for a literal comma and optional quotes.
    /// An empty body (`#@#+js()`) returns nil: that exception turns every scriptlet off on its sites.
    public static func parse(_ body: Substring) -> ScriptletCall? {
        var parts: [String] = []
        var current = ""
        var escaped = false
        var quote: Character?
        for character in body {
            if escaped {
                if character != "," { current.append("\\") }
                current.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if let open = quote {
                if character == open { quote = nil }
                current.append(character)
            } else if "'\"`".contains(character), current.allSatisfy(\.isWhitespace) {
                quote = character // a quoted argument can contain commas
                current.append(character)
            } else if character == "," {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        if escaped { current.append("\\") }
        parts.append(current)
        let trimmed = parts.map { part -> String in
            let value = part.trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, first == value.last, first == "'" || first == "\"" || first == "`" {
                return String(value.dropFirst().dropLast())
            }
            return value
        }
        guard let name = trimmed.first, !name.isEmpty else { return nil }
        return ScriptletCall(name: canonicalName(name), args: Array(trimmed.dropFirst()))
    }
}

/// A scriptlet filter line: which sites it's for (plain host names, `name.*` for every top-level domain).
public struct ScriptletFilter: Hashable, Sendable {
    /// nil for `#@#+js()`, which turns scriptlets off on `include`.
    public var call: ScriptletCall?
    public var include: [String]
    public var exclude: [String]
    public var isException: Bool
}

/// Every site-specific scriptlet from a group of lists, looked up per page load. Only pages on a listed site
/// get a script at all, so most pages pay nothing.
///
/// Held in the app for the whole session, so it's kept compact: each filter is stored once in `entries`
/// and sites point at it by number. Many uBO filters name hundreds of sites; storing a copy per site made
/// the index ten times larger in memory (about 10 MB for Strict with uBO's yearly lists).
public struct ScriptletIndex: Codable, Equatable, Sendable {
    public struct Entry: Codable, Hashable, Sendable {
        public var call: ScriptletCall
        /// Subdomains where this filter doesn't apply (`~sub.example.com`).
        public var excluded: [String]?
    }

    /// Each distinct filter once.
    public private(set) var entries: [Entry] = []
    /// By site: "example.com" (covers subdomains) or "example.*" (any top-level domain) → indexes into `entries`.
    public private(set) var sites: [String: [Int32]] = [:]
    /// `example.com#@#+js(…)`: these calls don't run on the site.
    public private(set) var exceptions: [String: Set<ScriptletCall>] = [:]
    /// `#@#+js()` and `@@…$document`: no scriptlets at all.
    public private(set) var disabledSites: Set<String> = []
    /// Where each entry is, while building. Not saved: a loaded index only gets merged and looked up.
    private var positions: [Entry: Int32] = [:]

    private enum CodingKeys: String, CodingKey { case entries, sites, exceptions, disabledSites }

    public init() {}

    public static func == (lhs: ScriptletIndex, rhs: ScriptletIndex) -> Bool {
        lhs.entries == rhs.entries && lhs.sites == rhs.sites && lhs.exceptions == rhs.exceptions
            && lhs.disabledSites == rhs.disabledSites
    }

    public var isEmpty: Bool { sites.isEmpty }
    /// How many (site, scriptlet) pairs there are.
    public var count: Int { sites.values.reduce(0) { $0 + $1.count } }

    mutating func add(_ filter: ScriptletFilter) {
        guard let call = filter.call else {
            disabledSites.formUnion(filter.include)
            return
        }
        if filter.isException {
            for site in filter.include { exceptions[site, default: []].insert(call) }
            return
        }
        let position = position(of: Entry(call: call, excluded: filter.exclude.isEmpty ? nil : filter.exclude))
        for site in filter.include where !(sites[site]?.contains(position) ?? false) {
            sites[site, default: []].append(position)
        }
    }

    private mutating func position(of entry: Entry) -> Int32 {
        if positions.isEmpty, !entries.isEmpty {
            for (index, existing) in entries.enumerated() { positions[existing] = Int32(index) }
        }
        if let known = positions[entry] { return known }
        entries.append(entry)
        positions[entry] = Int32(entries.count - 1)
        return Int32(entries.count - 1)
    }

    /// Exceptions without domains apply everywhere, so those calls are dropped outright.
    mutating func removeEverywhere(_ calls: Set<ScriptletCall>) {
        guard !calls.isEmpty else { return }
        for (site, positions) in sites {
            let kept = positions.filter { !calls.contains(entries[Int($0)].call) }
            sites[site] = kept.isEmpty ? nil : kept
        }
    }

    mutating func disable(on sites: [String]) {
        disabledSites.formUnion(sites)
    }

    /// Combines groups (an exception in one list applies to filters from another).
    public mutating func merge(_ other: ScriptletIndex) {
        var moved: [Int32: Int32] = [:]
        for (site, theirs) in other.sites {
            for position in theirs {
                let mine: Int32
                if let known = moved[position] {
                    mine = known
                } else {
                    mine = self.position(of: other.entries[Int(position)])
                    moved[position] = mine
                }
                if !(sites[site]?.contains(mine) ?? false) { sites[site, default: []].append(mine) }
            }
        }
        for (site, calls) in other.exceptions { exceptions[site, default: []].formUnion(calls) }
        disabledSites.formUnion(other.disabledSites)
        positions = [:] // only needed while building
    }

    /// The scriptlets to run on a page at `url`, in list order.
    public func calls(for url: URL?) -> [ScriptletCall] {
        guard !sites.isEmpty, let host = url?.host()?.lowercased(), !host.isEmpty else { return [] }
        let keys = Self.lookupKeys(for: host)
        if keys.contains(where: disabledSites.contains) { return [] }
        let excepted = keys.reduce(into: Set<ScriptletCall>()) { $0.formUnion(exceptions[$1] ?? []) }
        var seen = Set<ScriptletCall>()
        var result: [ScriptletCall] = []
        for key in keys {
            for position in sites[key] ?? [] {
                let entry = entries[Int(position)]
                guard !excepted.contains(entry.call), !seen.contains(entry.call) else { continue }
                if let excluded = entry.excluded, excluded.contains(where: { Self.host(host, isWithin: $0) }) { continue }
                seen.insert(entry.call)
                result.append(entry.call)
            }
        }
        return result
    }

    /// "a.b.example.co.uk" → itself and each parent domain, plus "example.co.*"-style entity forms.
    static func lookupKeys(for host: String) -> [String] {
        let labels = host.split(separator: ".").map(String.init)
        var keys: [String] = []
        for start in labels.indices {
            let suffix = labels[start...]
            keys.append(suffix.joined(separator: "."))
            // Entity: everything up to the last one or two labels, then ".*".
            for tld in 1...2 where suffix.count > tld {
                keys.append(suffix.dropLast(tld).joined(separator: ".") + ".*")
            }
        }
        return keys
    }

    static func host(_ host: String, isWithin domain: String) -> Bool {
        if domain.hasSuffix(".*") {
            return lookupKeys(for: host).contains(domain)
        }
        return host == domain || host.hasSuffix("." + domain)
    }
}
