import Foundation

/// A site's own search, for "open spotify.com and find X": the search runs on Spotify instead of the web.
/// Uses the built-in bangs, which already know each site's search address.
public enum SiteSearch {
    /// The bang for the site `url` is on, or nil when Wisp doesn't know its search.
    public static func bang(for url: URL) -> Bang? {
        guard let host = url.host()?.lowercased() else { return nil }
        let site = bare(host)
        return BangCatalog.builtIn.first { bang in bang.host.map { bare($0.lowercased()) } == site }
    }

    /// Subdomains that are the site itself, not another product on it: open.spotify.com is Spotify, but
    /// maps.apple.com isn't apple.com.
    static let sameSitePrefixes = ["www.", "open.", "search.", "en.", "m."]

    static func bare(_ host: String) -> String {
        for prefix in sameSitePrefixes where host.hasPrefix(prefix) { return String(host.dropFirst(prefix.count)) }
        return host
    }
}
