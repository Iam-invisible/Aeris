import Foundation

/// A proxy server that a Space's pages go through: SOCKS5 (Tor, SSH tunnels, most proxy services), HTTP, or
/// HTTPS (HTTP with the connection to the proxy encrypted).
///
/// Why: one Space can browse from a different network identity (a work proxy, Tor, a proxy in another country)
/// while the others go direct. WebKit sets proxies per website data store, so a proxy belongs to a Space with its
/// own cookies, or to the shared store (every other Space and private windows); see `BrowserSettings.proxy(for:)`.
/// The password isn't here: it's in the Keychain under `id`, so the settings file never holds it.
public struct ProxyServer: Codable, Hashable, Identifiable, Sendable {
    /// How Wisp talks to the proxy.
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case socks5, http, https

        public var displayName: String {
            switch self {
            case .socks5: "SOCKS5"
            case .http: "HTTP"
            case .https: "HTTPS"
            }
        }

        /// The usual port, filled in when the field is empty.
        public var defaultPort: Int {
            switch self {
            case .socks5: 1080
            case .http: 8080
            case .https: 443
            }
        }
    }

    public var id: UUID
    public var kind: Kind
    /// A name or address, without brackets for IPv6.
    public var host: String
    public var port: Int
    /// Empty when the proxy doesn't ask for one.
    public var username: String
    /// Whether a password is saved in the Keychain for `id`.
    public var hasPassword: Bool

    public init(id: UUID = UUID(), kind: Kind = .socks5, host: String, port: Int, username: String = "",
                hasPassword: Bool = false) {
        self.id = id
        self.kind = kind
        self.host = host
        self.port = port
        self.username = username
        self.hasPassword = hasPassword
    }

    /// Tor Browser's own SOCKS port. While Tor Browser is open, any app can send its traffic through Tor here.
    public static let torBrowserPort = 9150

    /// Pages go through Tor Browser's Tor connection.
    public static func torBrowser() -> ProxyServer {
        ProxyServer(kind: .socks5, host: "127.0.0.1", port: torBrowserPort)
    }

    public var isTorBrowser: Bool {
        kind == .socks5 && port == Self.torBrowserPort && Self.isLoopback(host)
    }

    /// "127.0.0.1:9150", "[::1]:1080".
    public var address: String {
        host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
    }

    /// "SOCKS5 127.0.0.1:9150", or "Tor Browser" for its port.
    public var summary: String {
        isTorBrowser ? "Tor Browser" : "\(kind.displayName) \(address)"
    }

    // MARK: Reading what people type

    /// What's wrong with a server and port, in a sentence, or nil when they can be used.
    public static func problem(host: String, port: Int?) -> String? {
        let host = host.trimmingCharacters(in: .whitespaces)
        if host.isEmpty { return "Enter the proxy's server." }
        if host.contains(where: { $0.isWhitespace || "/?#@".contains($0) }) { return "That server name has characters a server can't have." }
        guard let port else { return "Enter the proxy's port." }
        if !(1...65_535).contains(port) { return "The port is a number from 1 to 65535." }
        return nil
    }

    /// Reads a pasted proxy address: "host:port", "[::1]:1080", or a URL such as "socks5://user@host:1080",
    /// "socks5h://host", "http://host:3128" or "https://host". Returns nil for anything else. A password in the
    /// URL is returned separately so the caller can put it in the Keychain.
    public static func parse(_ text: String, defaultKind: Kind = .socks5) -> (server: ProxyServer, password: String?)? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var kind = defaultKind
        if let range = text.range(of: "://") {
            switch text[..<range.lowerBound].lowercased() {
            case "socks", "socks5", "socks5h": kind = .socks5
            case "http": kind = .http
            case "https": kind = .https
            default: return nil
            }
            text = String(text[range.upperBound...])
        }
        if let slash = text.firstIndex(of: "/") { text = String(text[..<slash]) }
        var username = ""
        var password: String?
        if let at = text.lastIndex(of: "@") {
            let credentials = text[..<at]
            text = String(text[text.index(after: at)...])
            if let colon = credentials.firstIndex(of: ":") {
                username = String(credentials[..<colon]).removingPercentEncoding ?? String(credentials[..<colon])
                let secret = String(credentials[credentials.index(after: colon)...])
                password = secret.removingPercentEncoding ?? secret
            } else {
                username = String(credentials).removingPercentEncoding ?? String(credentials)
            }
        }
        let host: String
        var port: Int?
        if text.hasPrefix("["), let close = text.firstIndex(of: "]") {
            host = String(text[text.index(after: text.startIndex)..<close])
            let rest = text[text.index(after: close)...]
            if rest.hasPrefix(":") { port = Int(rest.dropFirst()) } else if !rest.isEmpty { return nil }
        } else if text.filter({ $0 == ":" }).count == 1, let colon = text.firstIndex(of: ":") {
            host = String(text[..<colon])
            port = Int(text[text.index(after: colon)...])
            if port == nil { return nil }
        } else {
            host = text // a bare name, or an IPv6 address without a port
        }
        let finalPort = port ?? kind.defaultPort
        guard problem(host: host, port: finalPort) == nil else { return nil }
        let server = ProxyServer(kind: kind, host: host, port: finalPort, username: username,
                                 hasPassword: !(password ?? "").isEmpty)
        return (server, (password ?? "").isEmpty ? nil : password)
    }

    static func isLoopback(_ host: String) -> Bool {
        ["127.0.0.1", "localhost", "::1"].contains(host.lowercased())
    }
}

#if !STOCK_WISP
extension BrowserSettings {
    /// The proxy a Space's pages use. A Space with its own cookies has its own proxy (or none); every Space that
    /// shares cookies uses the shared one, since WebKit sets proxies per website data store.
    public func proxy(for space: Space) -> ProxyServer? {
        space.isolatesData ? space.proxy : proxy
    }

    /// Spaces that use the shared website data, and so the shared proxy.
    public var spacesUsingSharedProxy: [Space] {
        spaces.filter { !$0.isolatesData }
    }
}
#endif
