import Foundation

/// Decides which saved logins belong to a page. A login saved on one host also fills on the same site's other
/// hosts ("accounts.example.com" fills on "www.example.com"), but never across a shared hosting suffix like
/// "github.io", where every subdomain belongs to someone else. Uses a small built-in suffix list instead of the
/// full Public Suffix List to stay tiny; it's a heuristic, not a security boundary on its own.
public enum LoginSite {
    /// How well a login matches a page. `exactHost` ranks above `sameSite`.
    public enum Match: Comparable, Sendable {
        case sameSite, exactHost
    }

    /// The page's lowercased host, or nil for anything that isn't an http(s) page.
    public static func host(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host(percentEncoded: false)?.lowercased() else { return nil }
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        while host.hasSuffix(".") { host.removeLast() }
        return host.isEmpty ? nil : host
    }

    /// The registrable part of a host ("mail.example.co.uk" → "example.co.uk"). IP addresses and "localhost"
    /// come back unchanged; a leading "www." is dropped.
    public static func site(forHost host: String) -> String {
        var host = host.lowercased()
        while host.hasSuffix(".") { host.removeLast() }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if host == "localhost" || isIPAddress(host) { return host }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 2 else { return host }
        let lastTwo = labels.suffix(2).joined(separator: ".")
        let keep = multiPartSuffixes.contains(lastTwo) ? 3 : 2
        return labels.suffix(keep).joined(separator: ".")
    }

    /// Whether Wisp may fill a password on this page: any https page, and plain http only on this Mac
    /// (localhost, loopback addresses, and ".localhost" / ".test" development hosts).
    public static func canFill(_ url: URL) -> Bool {
        guard let host = host(of: url) else { return false }
        if url.scheme?.lowercased() == "https" { return true }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
            || host.hasSuffix(".localhost") || host.hasSuffix(".test")
    }

    /// How `login` matches the page at `url`, or nil when it's for another site. Doesn't check the scheme;
    /// ask `canFill` first.
    public static func match(_ login: SavedLogin, url: URL) -> Match? {
        guard let pageHost = host(of: url) else { return nil }
        let loginHost = login.host.lowercased()
        if loginHost == pageHost || stripWWW(loginHost) == stripWWW(pageHost) { return .exactHost }
        return site(forHost: loginHost) == site(forHost: pageHost) ? .sameSite : nil
    }

    /// The logins that fill on `url`: exact host first, then most recently used, then by username.
    public static func logins(_ logins: [SavedLogin], for url: URL) -> [SavedLogin] {
        logins.compactMap { login in match(login, url: url).map { (login, $0) } }
            .sorted { a, b in
                if a.1 != b.1 { return a.1 > b.1 }
                let aDate = a.0.lastUsed ?? a.0.modified, bDate = b.0.lastUsed ?? b.0.modified
                if aDate != bDate { return aDate > bDate }
                return a.0.username.localizedStandardCompare(b.0.username) == .orderedAscending
            }
            .map(\.0)
    }

    /// The logins whose username fits what's typed so far, for the suggestions under a sign-in field: usernames
    /// that start with it first, then ones with a word (after `@`, `.`, `_`, `-`, `+` or a space) that starts
    /// with it, then ones that contain it anywhere. Case and accents don't matter; otherwise `logins` keeps its
    /// order. Empty or blank text matches everything.
    public static func logins(_ logins: [SavedLogin], matching typed: String) -> [SavedLogin] {
        let typed = typed.trimmingCharacters(in: .whitespaces)
        guard !typed.isEmpty else { return logins }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let separators = CharacterSet(charactersIn: "@._-+ ")
        func rank(_ login: SavedLogin) -> Int? {
            let name = login.username
            guard let found = name.range(of: typed, options: options) else { return nil }
            if found.lowerBound == name.startIndex { return 0 }
            let words = name.components(separatedBy: separators)
            if words.contains(where: { $0.range(of: typed, options: options.union(.anchored)) != nil }) { return 1 }
            return 2
        }
        return logins.enumerated()
            .compactMap { index, login in rank(login).map { (index, $0, login) } }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }
            .map(\.2)
    }

    private static func stripWWW(_ host: String) -> String {
        host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func isIPAddress(_ host: String) -> Bool {
        if host.contains(":") { return true }
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
    }

    /// Two-label suffixes under which each extra label is a separate owner: country second-level domains and
    /// shared hosting platforms.
    static let multiPartSuffixes: Set<String> = [
        // United Kingdom, Australia, New Zealand
        "co.uk", "org.uk", "ac.uk", "gov.uk", "me.uk", "net.uk", "ltd.uk", "plc.uk", "nhs.uk", "sch.uk",
        "com.au", "net.au", "org.au", "edu.au", "gov.au", "id.au", "asn.au",
        "co.nz", "net.nz", "org.nz", "govt.nz", "ac.nz", "school.nz",
        // Asia
        "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp", "gr.jp", "ed.jp", "lg.jp",
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn",
        "com.tw", "net.tw", "org.tw", "edu.tw", "gov.tw",
        "com.hk", "net.hk", "org.hk", "edu.hk", "gov.hk",
        "co.in", "net.in", "org.in", "gov.in", "ac.in", "firm.in", "gen.in", "ind.in",
        "co.kr", "or.kr", "ne.kr", "go.kr", "ac.kr", "re.kr",
        "com.sg", "net.sg", "org.sg", "edu.sg", "gov.sg",
        "com.my", "net.my", "org.my", "edu.my", "gov.my",
        "co.id", "or.id", "ac.id", "go.id", "web.id",
        "co.th", "ac.th", "in.th", "go.th", "or.th",
        "com.ph", "net.ph", "org.ph", "com.vn", "net.vn", "com.pk", "com.bd", "com.np", "com.lk", "com.kh",
        "co.il", "org.il", "ac.il", "gov.il", "com.sa", "com.qa", "com.kw", "com.om", "com.bh",
        // Americas
        "com.br", "net.br", "org.br", "gov.br", "edu.br",
        "com.mx", "org.mx", "gob.mx", "edu.mx",
        "com.ar", "gob.ar", "com.co", "gov.co", "com.pe", "gob.pe", "com.ve", "com.ec", "com.uy", "com.py",
        "com.bo", "co.cr", "com.gt", "com.do", "com.pr",
        // Europe, Africa
        "com.tr", "net.tr", "org.tr", "gov.tr", "edu.tr",
        "com.ua", "com.pl", "com.es", "com.pt", "com.ru", "com.gr", "com.cy", "co.at", "or.at", "ac.at",
        "co.za", "org.za", "gov.za", "ac.za", "web.za", "com.ng", "com.eg", "co.ke", "or.ke", "com.gh",
        "co.ma", "co.tz", "co.ug",
        // Shared hosting: every subdomain is someone else's site.
        "github.io", "gitlab.io", "bitbucket.io", "codeberg.page", "herokuapp.com", "vercel.app", "now.sh",
        "netlify.app", "pages.dev", "workers.dev", "web.app", "firebaseapp.com", "appspot.com",
        "blogspot.com", "azurewebsites.net", "azurestaticapps.net", "cloudfront.net", "cloudfunctions.net",
        "onrender.com", "fly.dev", "glitch.me", "surge.sh", "neocities.org", "readthedocs.io",
        "ngrok.io", "ngrok-free.app", "repl.co", "replit.app", "deno.dev", "railway.app", "webflow.io",
        "myshopify.com", "wixsite.com", "carrd.co",
    ]
}
