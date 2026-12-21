import BrowserCore
import Foundation
import Network
import WebKit

extension WebProfile {
    /// Sends this profile's pages through `server` (nil: direct). WebKit applies it to the whole data store, so
    /// open tabs use it from their next request. Failover is off: if the proxy can't be reached, pages fail
    /// instead of quietly going direct. Pages on this Mac (localhost) always go direct.
    public func setProxy(_ server: ProxyServer?, password: String?) {
        let hasPassword = !(password ?? "").isEmpty
        guard server != appliedProxy || hasPassword != appliedProxyHasPassword else { return }
        appliedProxy = server
        appliedProxyHasPassword = hasPassword
        proxy = server
        proxiedSession?.invalidateAndCancel()
        guard let server else {
            dataStore.proxyConfigurations = []
            proxiedSession = nil
            return
        }
        let configuration = Self.proxyConfiguration(for: server, password: password)
        dataStore.proxyConfigurations = [configuration]
        let session = URLSessionConfiguration.ephemeral
        session.proxyConfigurations = [configuration]
        session.httpCookieAcceptPolicy = .never
        session.httpShouldSetCookies = false
        session.timeoutIntervalForRequest = 15
        proxiedSession = URLSession(configuration: session)
    }

    /// Network's description of `server`. Also used by Settings' Test button, so it tests exactly what pages use.
    public nonisolated static func proxyConfiguration(for server: ProxyServer, password: String?) -> ProxyConfiguration {
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(server.host),
                                           port: NWEndpoint.Port(integerLiteral: UInt16(clamping: server.port)))
        var configuration = switch server.kind {
        case .socks5: ProxyConfiguration(socksv5Proxy: endpoint)
        case .http: ProxyConfiguration(httpCONNECTProxy: endpoint)
        case .https: ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: NWProtocolTLS.Options())
        }
        configuration.allowFailover = false
        configuration.excludedDomains = ["localhost"]
        if !server.username.isEmpty || !(password ?? "").isEmpty {
            configuration.applyCredential(username: server.username, password: password ?? "")
        }
        return configuration
    }
}
