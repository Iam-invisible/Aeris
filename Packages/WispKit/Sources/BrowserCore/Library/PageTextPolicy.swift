import Foundation

/// Which pages "Where did I read that?" may remember the words of, and how much of them.
///
/// Why so careful: the index holds what you read, which can be more private than where you went. So: only pages you
/// stayed on (20 seconds), never private windows, never sites where you turned Shields off, and never banking, health,
/// mail, password or sign-in pages. Everything stays in the history database on this Mac.
public enum PageTextPolicy {
    /// How long a page has to be in front before its words are kept.
    public static let dwell: Duration = .seconds(20)
    /// At most this many characters of a page are kept.
    public static let maximumCharacters = 60_000
    /// Pages with less readable text than this aren't worth searching.
    public static let minimumCharacters = 200
    /// The index keeps at most this many pages; the oldest go first.
    public static let maximumPages = 5_000

    /// Sites (and their subdomains) that are never indexed.
    public static let sensitiveSites: [String] = [
        // Mail and messages
        "mail.google.com", "outlook.live.com", "outlook.office.com", "outlook.office365.com", "mail.yahoo.com",
        "icloud.com", "proton.me", "protonmail.com", "fastmail.com", "messages.google.com", "web.whatsapp.com",
        "messenger.com", "discord.com", "slack.com", "teams.microsoft.com", "web.telegram.org",
        // Money
        "paypal.com", "venmo.com", "chase.com", "bankofamerica.com", "wellsfargo.com", "citi.com", "capitalone.com",
        "americanexpress.com", "discover.com", "usbank.com", "schwab.com", "fidelity.com", "vanguard.com",
        "robinhood.com", "coinbase.com", "stripe.com", "wise.com", "revolut.com", "monzo.com", "mint.intuit.com",
        // Health
        "mychart.org", "mychart.com", "patient.portal", "healthvault.com", "zocdoc.com",
        // Passwords and accounts
        "1password.com", "bitwarden.com", "lastpass.com", "dashlane.com", "accounts.google.com", "appleid.apple.com",
        "account.apple.com", "login.microsoftonline.com", "login.live.com",
        // Government and taxes
        "irs.gov", "ssa.gov", "login.gov", "gov.uk",
    ]

    /// Words in a host or path (whole words, so "syntax" isn't "tax") that mark a page as sensitive anywhere.
    private static let sensitiveWords: Set<String> = ["bank", "banking", "login", "signin", "logon", "password", "passwords",
                                                      "checkout", "billing", "payment", "payments", "wallet", "patient",
                                                      "medical", "tax", "taxes", "2fa", "mfa"]
    private static let sensitivePhrases = ["sign-in", "sign_in", "log-in", "account/security"]

    private static func hasSensitiveWord(host: String, path: String) -> Bool {
        let separators = CharacterSet(charactersIn: "./-_?=&")
        let words = (host + "/" + path).components(separatedBy: separators).filter { !$0.isEmpty }
        return words.contains(where: sensitiveWords.contains) || sensitivePhrases.contains(where: path.contains)
    }

    /// Whether a page may be indexed.
    /// - Parameters:
    ///   - shieldsOffSites: sites where you turned Shields off (often sites that need special care).
    public static func mayIndex(_ url: URL, isPrivate: Bool, shieldsOffSites: Set<String>) -> Bool {
        guard !isPrivate, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              var host = url.host()?.lowercased(), !host.isEmpty else { return false }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if host == "localhost" || host.hasSuffix(".local") || host.allSatisfy({ $0.isNumber || $0 == "." }) { return false }
        if shieldsOffSites.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return false }
        return !looksSensitive(url)
    }

    /// Mail, money, health, accounts and sign-in pages, by their address.
    public static func looksSensitive(_ url: URL) -> Bool {
        guard var host = url.host()?.lowercased() else { return false }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return sensitiveSites.contains { host == $0 || host.hasSuffix("." + $0) }
            || hasSensitiveWord(host: host, path: url.path().lowercased())
    }

    /// The text to index: white space collapsed, cut at the limit. Nil when there's too little to bother.
    public static func indexableText(_ text: String) -> String? {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard collapsed.count >= minimumCharacters else { return nil }
        return collapsed.count > maximumCharacters ? String(collapsed.prefix(maximumCharacters)) : collapsed
    }
}

/// A page found by its words: "Where did I read that?".
public struct PageTextMatch: Equatable, Sendable, Identifiable {
    public var url: URL
    public var title: String
    /// A few words around the match, with the matching words between the control characters U+0002 and U+0003.
    public var snippet: String
    public var indexed: Date

    public var id: String { url.absoluteString }

    public init(url: URL, title: String, snippet: String, indexed: Date) {
        self.url = url
        self.title = title
        self.snippet = snippet
        self.indexed = indexed
    }

    /// The snippet split into plain and matching parts, for drawing the matches in bold.
    public var snippetParts: [(text: String, isMatch: Bool)] {
        var parts: [(String, Bool)] = []
        var rest = Substring(snippet)
        while let open = rest.firstIndex(of: "\u{2}") {
            if open > rest.startIndex { parts.append((String(rest[rest.startIndex..<open]), false)) }
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: "\u{3}") else {
                parts.append((String(rest[afterOpen...]), true))
                return parts
            }
            parts.append((String(rest[afterOpen..<close]), true))
            rest = rest[rest.index(after: close)...]
        }
        if !rest.isEmpty { parts.append((String(rest), false)) }
        return parts
    }

    /// The snippet without the match markers.
    public var plainSnippet: String { snippet.replacingOccurrences(of: "\u{2}", with: "").replacingOccurrences(of: "\u{3}", with: "") }
}
