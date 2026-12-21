import Foundation

/// How strict WebKit is with a site's pages.
///
/// Why: most attacks through a web page go after the JavaScript JIT or memory bugs. WebKit can turn the JIT off,
/// add memory protections and keep the page in a separate process (`hardened`, sites work as usual), or apply
/// Apple's Lockdown Mode to just that site (`lockdown`, which also turns off web fonts, WebGL and other complex
/// features). Hardening a bank, email or an unfamiliar site costs a little speed there and nothing elsewhere.
public enum HardeningLevel: String, Codable, CaseIterable, Sendable {
    case standard, hardened, lockdown

    public var displayName: String {
        switch self {
        case .standard: "Standard"
        case .hardened: "Hardened"
        case .lockdown: "Lockdown"
        }
    }

    /// One line on what the level does, for the Shields panel and Settings.
    public var summary: String {
        switch self {
        case .standard: "WebKit's usual protections."
        case .hardened: "No JavaScript JIT, extra memory protection and a process of its own. Pages work as usual, a little slower."
        case .lockdown: "Apple's Lockdown Mode for this site: also turns off web fonts, WebGL and other complex features. Some pages look plain or break."
        }
    }

    /// Whether this is at least as strict as `other`.
    public func isAtLeast(_ other: HardeningLevel) -> Bool {
        Self.allCases.firstIndex(of: self)! >= Self.allCases.firstIndex(of: other)!
    }
}

/// Which sites get a stricter (or, under a stricter default, the usual) level, and the level for every other site.
/// Keys are hosts without "www." (`ShieldsSite.key`) and cover subdomains; the most specific one wins.
public struct SiteHardening: Codable, Hashable, Sendable {
    /// The level for sites that aren't on the list.
    public var everySite: HardeningLevel = .standard
    public var sites: [String: HardeningLevel] = [:]

    public init(everySite: HardeningLevel = .standard, sites: [String: HardeningLevel] = [:]) {
        self.everySite = everySite
        self.sites = sites
    }

    /// The level for a page. Non-web pages (Wisp's own, `about:`) get the default.
    public func level(for url: URL?) -> HardeningLevel {
        guard !sites.isEmpty, var host = ShieldsSite.key(for: url) else { return everySite }
        while true {
            if let level = sites[host] { return level }
            guard let dot = host.firstIndex(of: ".") else { return everySite }
            host = String(host[host.index(after: dot)...])
        }
    }

    /// The entry that decides `url`'s level, if one does (it may be a parent domain's).
    public func entry(for url: URL?) -> String? {
        guard var host = ShieldsSite.key(for: url) else { return nil }
        while true {
            if sites[host] != nil { return host }
            guard let dot = host.firstIndex(of: ".") else { return nil }
            host = String(host[host.index(after: dot)...])
        }
    }

    /// Sets the level for `url`'s site. Choosing the default removes the entry, along with any parent domain's
    /// entry that would otherwise still decide it.
    public mutating func set(_ level: HardeningLevel, for url: URL?) {
        guard let key = ShieldsSite.key(for: url) else { return }
        if level == everySite {
            sites[key] = nil
            while let entry = entry(for: url), self.level(for: url) != level { sites[entry] = nil }
        } else {
            sites[key] = level
        }
    }

    /// Changes the default and drops entries that now match it (they'd do nothing).
    public mutating func setEverySite(_ level: HardeningLevel) {
        everySite = level
        sites = sites.filter { $0.value != level }
    }
}
