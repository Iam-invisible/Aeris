import Foundation

/// HTTPS-only mode for one tab: plain `http://` page loads are tried over `https://` first, and only if the
/// site really can't do HTTPS does the tab offer the `http://` page (behind a warning).
///
/// Why our own: WebKit's `upgradeKnownHostsToHTTPS` only covers its built-in list of HTTPS sites. This
/// covers every site, like Safari's and Chrome's HTTPS-first modes. Kept as a value type so the decisions
/// (including redirect loops) are unit-tested without a web view.
public struct HTTPSOnlyState: Sendable {
    public enum Decision: Equatable, Sendable {
        /// Load as asked.
        case allow
        /// Cancel and load this `https://` address instead.
        case upgrade(URL)
        /// The site sent us back to `http://`: show the warning page for this address.
        case fallback(URL)
    }

    /// The `http://` address being tried over HTTPS, until the server answers or the load fails.
    public private(set) var pending: URL?
    /// Upgrades in a row without the server answering, to catch sites that bounce between hosts.
    private var hops = 0
    private static let maxHops = 4

    public init() {}

    /// Called for each main-frame navigation, including server redirects.
    /// - Parameter allowedHosts: hosts the user chose to open over HTTP this session.
    public mutating func decide(_ url: URL, allowedHosts: Set<String>) -> Decision {
        guard let secure = Self.upgraded(url), let host = url.host()?.lowercased(),
              !allowedHosts.contains(host) else { return .allow }
        if pending?.host()?.lowercased() == host || hops >= Self.maxHops {
            // The https:// page sent us straight back to http://, so the site doesn't really support HTTPS.
            reset()
            return .fallback(url)
        }
        pending = url
        hops += 1
        return .upgrade(secure)
    }

    /// The server answered over HTTPS, or a different page started loading: nothing is pending any more.
    public mutating func reset() {
        pending = nil
        hops = 0
    }

    /// The `https://` load failed with `code` (an `NSURLError` code). Returns the `http://` address to offer
    /// instead, or nil when the same failure would happen over HTTP too (unknown host, offline).
    public mutating func failed(code: Int) -> URL? {
        guard let pending else { return nil }
        reset()
        return Self.failsOverHTTPToo.contains(code) ? nil : pending
    }

    private static let failsOverHTTPToo: Set<Int> = [
        NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed, NSURLErrorNotConnectedToInternet,
        NSURLErrorInternationalRoamingOff, NSURLErrorDataNotAllowed,
    ]

    /// The `https://` form of a plain-HTTP web address, or nil when it shouldn't be upgraded: local and
    /// intranet hosts, IP addresses and custom ports (routers, printers and dev servers rarely have HTTPS).
    public static func upgraded(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == "http", let host = url.host()?.lowercased(), !host.isEmpty,
              !isLocal(host) else { return nil }
        if let port = url.port, port != 80 { return nil }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = "https"
        components.port = nil
        return components.url
    }

    private static let localSuffixes = [".local", ".localhost", ".test", ".internal", ".lan", ".home.arpa", ".home", ".corp"]

    /// Hosts on this computer or the local network, and IP addresses.
    public static func isLocal(_ host: String) -> Bool {
        let host = host.hasSuffix(".") ? String(host.dropLast()) : host
        if !host.contains(".") || host.contains(":") { return true } // "router", "localhost", IPv6
        if host.allSatisfy({ $0.isNumber || $0 == "." }) { return true } // IPv4
        return localSuffixes.contains { host.hasSuffix($0) }
    }
}
