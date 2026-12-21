import Foundation

/// Which sites focus mode blocks. A site covers its subdomains ("youtube.com" blocks "m.youtube.com"), and
/// whatever the user types is reduced to a bare host so pasted links work.
public enum FocusBlocklist {
    /// Common distractions offered as one-tap choices.
    public static let suggested: [String] = [
        "youtube.com", "x.com", "twitter.com", "reddit.com", "facebook.com", "instagram.com", "tiktok.com",
        "news.ycombinator.com", "netflix.com", "twitch.tv",
    ]

    /// Whether `url` is an http(s) page on one of `sites` or a subdomain of one. "www." is ignored on both sides.
    public static func isBlocked(_ url: URL, sites: Set<String>) -> Bool {
        guard !sites.isEmpty, let host = LoginSite.host(of: url) else { return false }
        let blocked = Set(sites.map(stripWWW))
        var candidate = stripWWW(host)
        while true {
            if blocked.contains(candidate) { return true }
            guard let dot = candidate.firstIndex(of: ".") else { return false }
            candidate = String(candidate[candidate.index(after: dot)...])
        }
    }

    /// The site to store for what the user typed: "https://www.YouTube.com/watch?v=1" → "youtube.com",
    /// " Reddit.com/ " → "reddit.com". Nil for empty text or a host without a dot (except "localhost").
    public static func normalizedSite(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard var host = URL(string: withScheme)?.host(percentEncoded: false)?.lowercased() else { return nil }
        while host.hasSuffix(".") { host.removeLast() }
        host = stripWWW(host)
        guard !host.isEmpty, !host.hasPrefix("."), !host.contains("..") else { return nil }
        return host.contains(".") || host == "localhost" ? host : nil
    }

    private static func stripWWW(_ host: String) -> String {
        let host = host.lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
