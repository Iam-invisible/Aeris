import Foundation

/// The sites Clean up leaves signed in (your favorites), matched by site, so "mail.example.com" in favorites also
/// keeps the cookies "accounts.example.com" and ".example.com" set.
///
/// Why by site: sign-in usually lives in cookies on the parent domain or a sibling host, so keeping only the exact
/// host would still sign you out. Uses `LoginSite.site(forHost:)`, which never joins hosts across a shared suffix
/// like "github.io".
public struct CleanupKeepList: Equatable, Sendable {
    public let sites: Set<String>

    public static let none = CleanupKeepList(sites: [])

    public init(sites: Set<String>) {
        self.sites = sites
    }

    /// The sites of these pages (favorites' addresses). Anything that isn't an http(s) page is skipped.
    public init(urls: [URL]) {
        sites = Set(urls.compactMap(LoginSite.host(of:)).map(LoginSite.site(forHost:)))
    }

    public var isEmpty: Bool { sites.isEmpty }

    /// Whether data for `domain` stays: a cookie's domain (".example.com") or a website data record's name
    /// ("example.com").
    public func keeps(domain: String) -> Bool {
        guard !sites.isEmpty else { return false }
        var host = domain.lowercased()
        while host.hasPrefix(".") { host.removeFirst() }
        guard !host.isEmpty else { return false }
        return sites.contains(LoginSite.site(forHost: host))
    }
}
