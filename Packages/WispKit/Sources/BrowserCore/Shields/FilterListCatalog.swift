import Foundation

/// How hard Shields block. Each level is a set of filter lists (see `FilterListCatalog`).
public enum ShieldsLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case off
    /// EasyList, EasyPrivacy and Peter Lowe's list: ads and trackers, rarely breaks a site.
    case standard
    /// Adds uBlock Origin's own lists: more annoyances, malware and tracking, slightly more breakage.
    case strict

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .standard: "Standard"
        case .strict: "Strict"
        }
    }
}

/// Lists compile into separate groups so one feature can be switched off without rebuilding the others.
public enum ShieldsGroup: String, Codable, CaseIterable, Sendable {
    case blocking
    case cookieBanners = "cookies"
}

/// A public filter list Wisp downloads and converts on the Mac. Lists are fetched from their maintainers
/// (not bundled), so they stay current and their licenses (GPLv3 / CC BY-SA) don't apply to the app.
public struct FilterListSource: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var url: URL
    /// The list may use `trusted-*` scriptlets, which rewrite page code and data. Only uBlock Origin's own lists.
    public var isTrusted: Bool
    /// Use only this list's scriptlets for these sites (and their subdomains). nil = the whole list.
    public var onlySites: [String]?

    public init(id: String, name: String, url: URL, isTrusted: Bool = false, onlySites: [String]? = nil) {
        self.id = id
        self.name = name
        self.url = url
        self.isTrusted = isTrusted
        self.onlySites = onlySites
    }

    /// The same list, but only its scriptlets for `sites`. Shares the download (same `id`).
    public func limited(to sites: [String]) -> FilterListSource {
        var copy = self
        copy.onlySites = sites
        return copy
    }
}

public enum FilterListCatalog {
    public static let easyList = source("easylist", "EasyList", "https://easylist.to/easylist/easylist.txt")
    public static let easyPrivacy = source("easyprivacy", "EasyPrivacy", "https://easylist.to/easylist/easyprivacy.txt")
    public static let peterLowe = source("peter-lowe", "Peter Lowe's ad and tracking server list",
                                         "https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=0&mimetype=plaintext")
    /// uBlock Origin's fixes for sites the other lists break. Exceptions only, so it's in every level.
    public static let ublockUnbreak = source("ubo-unbreak", "uBlock filters – Unbreak",
                                             "https://ublockorigin.github.io/uAssets/filters/unbreak.txt", trusted: true)
    public static let ublockFilters = source("ubo-filters", "uBlock filters",
                                             "https://ublockorigin.github.io/uAssets/filters/filters.txt", trusted: true)
    public static let ublockPrivacy = source("ubo-privacy", "uBlock filters – Privacy",
                                             "https://ublockorigin.github.io/uAssets/filters/privacy.txt", trusted: true)
    public static let ublockBadware = source("ubo-badware", "uBlock filters – Badware risks",
                                             "https://ublockorigin.github.io/uAssets/filters/badware.txt", trusted: true)
    /// uBlock Origin's short-lived fixes, where YouTube's latest ad workarounds usually land first.
    public static let ublockQuickFixes = source("ubo-quick-fixes", "uBlock filters – Quick fixes",
                                                "https://ublockorigin.github.io/uAssets/filters/quick-fixes.txt",
                                                trusted: true)
    /// YouTube serves its ads from the same servers and in the same data as its videos, so request blocking
    /// (EasyList) can't touch them. Only uBlock Origin's scriptlets can, so Standard takes just those from its
    /// lists. Strict takes the whole lists anyway.
    public static let youTubeSites = ["youtube.com", "youtube-nocookie.com", "youtubekids.com"]
    public static let easyListCookie = source("easylist-cookie", "EasyList Cookie",
                                              "https://secure.fanboy.co.nz/fanboy-cookiemonster.txt")

    public static func sources(for group: ShieldsGroup, level: ShieldsLevel) -> [FilterListSource] {
        switch (group, level) {
        case (_, .off): []
        case (.blocking, .standard): [easyList, easyPrivacy, peterLowe, ublockFilters.limited(to: youTubeSites),
                                      ublockQuickFixes.limited(to: youTubeSites), ublockUnbreak]
        case (.blocking, .strict): [easyList, easyPrivacy, peterLowe, ublockFilters, ublockPrivacy, ublockBadware,
                                    ublockQuickFixes, ublockUnbreak]
        case (.cookieBanners, _): [easyListCookie]
        }
    }

    #if !SHIELDS_HELPER && !STOCK_WISP
    /// The groups the settings ask for, with their lists. Empty when Shields are off.
    public static func wantedGroups(_ settings: BrowserSettings) -> [ShieldsGroup: [FilterListSource]] {
        var groups: [ShieldsGroup: [FilterListSource]] = [:]
        guard settings.shieldsLevel != .off else { return groups }
        groups[.blocking] = sources(for: .blocking, level: settings.shieldsLevel)
        if settings.hideCookieBanners { groups[.cookieBanners] = sources(for: .cookieBanners, level: settings.shieldsLevel) }
        return groups
    }

    #endif

    private static func source(_ id: String, _ name: String, _ url: String, trusted: Bool = false) -> FilterListSource {
        FilterListSource(id: id, name: name, url: URL(string: url)!, isTrusted: trusted)
    }
}

/// Which sites the user switched Shields off for. Keys are hosts without "www.", and cover subdomains.
public enum ShieldsSite {
    public static func key(for url: URL?) -> String? {
        guard let host = url?.host()?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Whether `url` is on one of `sites` (or a subdomain of one).
    public static func matches(_ url: URL?, anyOf sites: Set<String>) -> Bool {
        guard !sites.isEmpty, var host = key(for: url) else { return false }
        while true {
            if sites.contains(host) { return true }
            guard let dot = host.firstIndex(of: ".") else { return false }
            host = String(host[host.index(after: dot)...])
        }
    }
}
