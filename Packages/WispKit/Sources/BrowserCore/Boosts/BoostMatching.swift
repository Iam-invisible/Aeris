import Foundation

/// Picks which boost applies to a page. A boost for "example.com" also applies to "news.example.com", but a boost
/// for the subdomain itself wins over it, so the most specific customization is the one you see.
public enum BoostMatching {
    /// The enabled boost for `host`: its site equals the host (ignoring "www.") or is a parent domain of it. The
    /// longest site wins; ties go to the most recently changed.
    public static func boost(forHost host: String, in boosts: [Boost]) -> Boost? {
        let host = normalize(host)
        guard !host.isEmpty else { return nil }
        return boosts
            .filter { boost in
                let site = normalize(boost.site)
                return boost.isEnabled && !site.isEmpty && (host == site || host.hasSuffix("." + site))
            }
            .max { a, b in
                let aCount = normalize(a.site).count, bCount = normalize(b.site).count
                return aCount != bCount ? aCount < bCount : a.modified < b.modified
            }
    }

    /// The site key a new boost for `url` is saved under: the lowercased host without "www.", http(s) only.
    public static func siteKey(for url: URL) -> String? {
        guard let host = LoginSite.host(of: url) else { return nil }
        let key = normalize(host)
        return key.isEmpty ? nil : key
    }

    private static func normalize(_ host: String) -> String {
        var host = host.trimmingCharacters(in: .whitespaces).lowercased()
        while host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }
}
