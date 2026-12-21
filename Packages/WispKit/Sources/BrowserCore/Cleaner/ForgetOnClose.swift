import Foundation

/// Sites you asked Wisp to forget when you close them: once no tab is on the site any more, its cookies, site data,
/// cache and its pages in History and Rewind are removed.
///
/// Matched by registrable site ("example.co.uk" covers "accounts.shop.example.co.uk"), since a site signs you in
/// with cookies on its parent domain and sibling hosts; forgetting one host would leave you signed in. Never across a
/// shared suffix like "github.io" (`LoginSite.site(forHost:)`).
public enum ForgetOnClose {
    /// The name a page's site is kept under, or nil for anything that isn't an http(s) page.
    public static func site(for url: URL?) -> String? {
        guard let url, let host = LoginSite.host(of: url) else { return nil }
        return LoginSite.site(forHost: host)
    }

    /// Whether a cookie's domain (".example.com") or a website data record's name ("example.com") is on one of `sites`.
    public static func covers(domain: String, in sites: Set<String>) -> Bool {
        var host = domain.lowercased()
        while host.hasPrefix(".") { host.removeFirst() }
        return !host.isEmpty && sites.contains(LoginSite.site(forHost: host))
    }

    /// Which of the sites visited since they were last forgotten (`pending`) can go now: still on the list and not
    /// open in any tab. A site that's turned off for forgetting since is just dropped.
    public static func due(_ pending: Set<String>, list: Set<String>, open: [URL]) -> Set<String> {
        let openSites = Set(open.compactMap(site(for:)))
        return pending.intersection(list).subtracting(openSites)
    }
}
