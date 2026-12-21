import Foundation

/// One tile on the new-tab start page: a site you saved as a favorite or visit often.
///
/// Why its own type: favorites and history rows look different, but the start page draws them the same way,
/// one tile per site, so both are turned into this before they reach the view.
public struct StartPageSite: Sendable, Equatable, Identifiable, Hashable {
    public enum Source: Sendable, Equatable, Hashable { case favorite(id: Int64), history }

    public var host: String
    public var url: URL
    public var name: String
    public var source: Source

    public var id: String { host }

    public init(host: String, url: URL, name: String, source: Source) {
        self.host = host
        self.url = url
        self.name = name
        self.source = source
    }
}

/// A site as history sees it: all its pages folded into one row (`LibraryDatabase.topSites`).
public struct VisitedSite: Sendable, Equatable {
    public var host: String
    /// The site's most visited page; its title usually names the site.
    public var topURL: URL
    public var topTitle: String
    public var score: Int
    public var lastVisit: Date

    public init(host: String, topURL: URL, topTitle: String, score: Int, lastVisit: Date) {
        self.host = host
        self.topURL = topURL
        self.topTitle = topTitle
        self.score = score
        self.lastVisit = lastVisit
    }
}

/// Picks and names the start page's tiles.
public enum StartPageSites {
    /// Favorites first (in your order), then the sites you visit most that aren't already there.
    /// A site you haven't opened in a while counts for less, so the tiles follow what you use now.
    public static func tiles(favorites: [(id: Int64, url: URL, title: String)], visited: [VisitedSite],
                             limit: Int, now: Date = .now) -> [StartPageSite] {
        var seen = Set<String>()
        var result: [StartPageSite] = []
        for favorite in favorites {
            let host = normalizedHost(favorite.url)
            guard !host.isEmpty, seen.insert(host).inserted else { continue }
            result.append(StartPageSite(host: host, url: favorite.url,
                                        name: shortName(title: favorite.title, host: host),
                                        source: .favorite(id: favorite.id)))
            if result.count == limit { return result }
        }
        let ranked = visited.sorted { weight($0, now: now) > weight($1, now: now) }
        for site in ranked {
            let host = site.host.isEmpty ? normalizedHost(site.topURL) : site.host
            guard !host.isEmpty, !isLocal(host), seen.insert(host).inserted,
                  let root = rootURL(of: site.topURL) else { continue }
            let name = historyName(title: site.topTitle, host: host)
            // Two hosts of one site (en. and fr.wikipedia.org) would make two identical tiles: keep the busier one.
            guard !result.contains(where: {
                $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }) else { continue }
            result.append(StartPageSite(host: host, url: root, name: name, source: .history))
            if result.count == limit { break }
        }
        return result
    }

    /// History titles may be captured mid-load or contain a stale notification count.
    /// Keep the saved titles of favorites separate from this cleanup.
    private static func historyName(title: String, host: String) -> String {
        let name = shortName(title: title, host: host)
            .replacingOccurrences(of: #"^\([0-9,]+\)\s*|\s*\([0-9,]+\)$"#, with: "", options: .regularExpression)
        switch name.lowercased() {
        case "", "loading...", "loading…", "working...", "working…", "just a moment...", "just a moment…":
            return fallbackName(host)
        default: return name
        }
    }

    /// Visits, halved for every two weeks since the last one.
    static func weight(_ site: VisitedSite, now: Date) -> Double {
        let days = max(0, now.timeIntervalSince(site.lastVisit) / 86_400)
        return Double(site.score) * pow(0.5, days / 14)
    }

    /// A short label for a tile: the site's own name from a page title ("GitHub" from
    /// "GitHub · Build and ship software"), or the host without "www." and the domain ending.
    public static func shortName(title: String, host: String) -> String {
        let separators = [" | ", " - ", " — ", " – ", " · ", ": ", " :: "]
        var best = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for separator in separators {
            let parts = best.components(separatedBy: separator).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count > 1 else { continue }
            // Sites put their name first ("GitHub · …") or last ("… - YouTube"); pick the part that matches the host.
            let key = hostKey(host)
            if let named = parts.first(where: {
                $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                    .replacingOccurrences(of: " ", with: "").contains(key)
            }) {
                best = named
            } else {
                best = parts[0]
            }
        }
        if best.isEmpty || best.count > 22 {
            return fallbackName(host)
        }
        return best
    }

    /// "mail.google.com" → "google": the part of the host that names the site.
    static func hostKey(_ host: String) -> String {
        let parts = host.lowercased().split(separator: ".")
        guard parts.count >= 2 else { return host.lowercased() }
        // "bbc.co.uk": skip a short second-level ending.
        if parts.count >= 3, parts[parts.count - 2].count <= 3, parts[parts.count - 1].count == 2 {
            return String(parts[parts.count - 3])
        }
        return String(parts[parts.count - 2])
    }

    static func fallbackName(_ host: String) -> String {
        let key = hostKey(host)
        guard let first = key.first else { return host }
        return first.uppercased() + key.dropFirst()
    }

    static func normalizedHost(_ url: URL) -> String {
        var host = (url.host() ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    static func rootURL(of url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = url.port
        components.path = "/"
        return components.url
    }

    static func isLocal(_ host: String) -> Bool {
        host == "localhost" || host.hasSuffix(".localhost") || host == "127.0.0.1" || host == "[::1]"
    }
}

/// The start page's greeting for the time of day.
public enum StartGreeting {
    public static func text(hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Hello, night owl"
        }
    }
}
