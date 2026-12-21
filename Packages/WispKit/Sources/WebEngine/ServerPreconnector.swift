import WebKit

/// Opens a connection to a server before any page asks for it: the command bar's top result while you type, or
/// a sleeping tab you point at. When you then press Return (or click), DNS, TCP and TLS are already done.
///
/// Why this way: the connection has to be in WebKit's own pool (in its network process, per data store) for the
/// page load to use it, so `URLSession` warm-ups don't help. WebKit's address-bar preconnect,
/// `-[WKWebView _preconnectToServer:]`, does exactly this and doesn't need a page: it works from a web view that
/// never loads anything, so this keeps one such web view per profile (no web content process, well under 1 MB).
/// It's private API, so it sits behind a `responds(to:)` check; without it nothing happens. See DECISIONS.md
/// "Faster page loads and fewer awake tabs".
@MainActor
final class ServerPreconnector {
    private static let selector = NSSelectorFromString("_preconnectToServer:")
    /// WebKit keeps an idle connection for a while; asking again for the same server sooner does nothing useful.
    private static let repeatAfter: TimeInterval = 10

    private let makeConfiguration: () -> WKWebViewConfiguration
    private var webView: WKWebView?
    private var recent: [URL: Date] = [:]

    init(makeConfiguration: @escaping () -> WKWebViewConfiguration) {
        self.makeConfiguration = makeConfiguration
    }

    /// `origin` is a server's root (`https://example.com/`). Returns whether a connection was asked for.
    @discardableResult
    func preconnect(to origin: URL, now: Date = .now) -> Bool {
        guard WKWebView.instancesRespond(to: Self.selector) else { return false }
        if let last = recent[origin], now.timeIntervalSince(last) < Self.repeatAfter { return false }
        let webView = webView ?? WKWebView(frame: .zero, configuration: makeConfiguration())
        self.webView = webView
        recent = recent.filter { now.timeIntervalSince($0.value) < Self.repeatAfter }
        recent[origin] = now
        webView.perform(Self.selector, with: origin)
        return true
    }
}
