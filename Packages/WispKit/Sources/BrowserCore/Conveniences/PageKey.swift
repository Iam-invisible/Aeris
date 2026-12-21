import Foundation

/// The address a page is remembered by, for typed text, reading positions and highlights: scheme, host without
/// "www.", path without a trailing slash, and the query with tracking parameters removed. The fragment is dropped,
/// so `#section-2` and the page itself are the same page.
///
/// Why: the same article is reached with different tracking tags and anchors; remembering it under one key means
/// "Continue from 40%" and your highlights find it again.
public enum PageKey {
    public static func key(for url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = url.path(percentEncoded: true)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        if path == "/" { path = "" }
        var key = host + path
        let cleaned = LinkCleaner.clean(url) ?? url
        if let query = URLComponents(url: cleaned, resolvingAgainstBaseURL: false)?.percentEncodedQuery, !query.isEmpty {
            let parts = query.split(separator: "&").map(String.init).sorted()
            key += "?" + parts.joined(separator: "&")
        }
        return key
    }
}
