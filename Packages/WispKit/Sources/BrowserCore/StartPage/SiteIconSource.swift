import Foundation

/// Ranks the icons advertised by an open page before Wisp spends bandwidth on a download.
public struct SiteIconSource: Sendable {
    public let url: URL
    private let pixels: Int

    public init?(href: String, sizes: String, type: String, rel: String) {
        guard let url = URL(string: href), Self.accepts(url) else { return nil }
        self.url = url
        let declared = sizes.lowercased().split(whereSeparator: \.isWhitespace).compactMap { size -> Int? in
            let parts = size.split(separator: "x")
            guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]), w == h, w > 0 else { return nil }
            return w
        }.max()
        if url.pathExtension.lowercased() == "svg" || type.lowercased() == "image/svg+xml" {
            pixels = .max
        } else {
            pixels = declared ?? (rel.lowercased().contains("apple-touch-icon") ? 180 : 32)
        }
    }

    private static func accepts(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased()) && url.host() != nil
            && url.user() == nil && url.password() == nil
    }

    /// Preserve the origin, including nonstandard ports, without sending bookmark paths or queries.
    public static func candidates(for page: URL, declared: [Self] = [], shortcut: Bool = false) -> [URL] {
        guard accepts(page) else { return [] }
        var seen = Set<URL>()
        let ranked = declared.sorted { $0.pixels > $1.pixels }.map(\.url)
        var paths = shortcut ? ["/apple-touch-icon.png", "/favicon.svg", "/favicon.ico"] : ["/favicon.ico"]
        // Google Search serves a 32 px favicon but exposes a 192 px mark on the same origin.
        // Never send another shortcut's host or URL to a favicon service.
        if shortcut, page.scheme == "https", page.port == nil,
           let host = page.host()?.lowercased(), host == "www.google.com" || host == "google.com" {
            paths.insert("/images/branding/product/2x/googleg_96dp.png", at: 0)
        }
        let standard = paths.compactMap { URL(string: $0, relativeTo: page)?.absoluteURL }
        return Array((ranked + standard).filter { seen.insert($0).inserted }.prefix(4))
    }
}
