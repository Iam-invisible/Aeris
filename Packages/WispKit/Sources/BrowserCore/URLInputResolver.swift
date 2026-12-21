import Foundation

/// What the user meant by what they typed into the command bar.
public enum ResolvedInput: Equatable, Sendable {
    case url(URL)
    case search(String)
}

/// Turns command-bar text into a URL or a search query, the way people expect from a browser:
/// "apple.com" → https://apple.com, "localhost:3000" → http://localhost:3000, "best pizza" → search.
public enum URLInputResolver {
    private static let explicitSchemes = ["http://", "https://", "file://"]
    private static let opaqueSchemes = ["about:", "data:", "view-source:", "blob:"]

    public static func resolve(_ raw: String) -> ResolvedInput? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()

        if explicitSchemes.contains(where: lower.hasPrefix) || opaqueSchemes.contains(where: lower.hasPrefix) {
            if let url = URL(string: text) ?? URL(string: text.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") {
                return .url(url)
            }
        }
        if text.contains(where: \.isWhitespace) { return .search(text) }

        // Pull out "host[:port]" from "host[:port]/path?query#fragment".
        let authority = text.prefix { !"/?#".contains($0) }
        var host = Substring(authority)
        if let colon = authority.lastIndex(of: ":") {
            let port = authority[authority.index(after: colon)...]
            guard !port.isEmpty, port.allSatisfy(\.isNumber) else { return .search(text) }
            host = authority[..<colon]
        }
        let hostString = host.lowercased()

        if hostString == "localhost" || isIPv4(hostString) || hostString.hasSuffix(".localhost") || hostString.hasSuffix(".test") || hostString.hasSuffix(".local") {
            return URL(string: "http://" + text).map(ResolvedInput.url) ?? .search(text)
        }
        if looksLikeDomain(hostString) {
            return URL(string: "https://" + text).map(ResolvedInput.url) ?? .search(text)
        }
        return .search(text)
    }

    static func isIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { part in
            guard let n = Int(part), part.allSatisfy(\.isNumber) else { return false }
            return (0...255).contains(n)
        }
    }

    static func looksLikeDomain(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }) else { return false }
        let tld = labels.last!
        let tldOK = (tld.count >= 2 && tld.allSatisfy(\.isLetter)) || tld.hasPrefix("xn--")
        let labelsOK = labels.allSatisfy { label in
            label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } && !label.hasPrefix("-") && !label.hasSuffix("-")
        }
        return tldOK && labelsOK
    }

    /// A comparable form of a URL for "is this tab already open?": no scheme, no "www.", no trailing slash.
    public static func normalizedKey(_ url: URL) -> String {
        var host = (url.host() ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = url.path()
        if path.hasSuffix("/") { path.removeLast() }
        let query = url.query().map { "?" + $0 } ?? ""
        return host + path + query
    }
}
