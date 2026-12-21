import WebKit

/// The process a page runs in, for the Activity Monitor's per-tab memory and CPU. WebKit only offers it as
/// private API (`-[WKWebView _webProcessIdentifier]`), so it's read behind a `responds(to:)` check and the
/// Activity Monitor falls back to totals when it's missing. See DECISIONS.md "Activity Monitor".
extension WKWebView {
    private static let processIdentifierKey = "_webProcessIdentifier"

    /// Whether this WebKit reports page processes at all.
    public static var canReportWebProcessID: Bool {
        instancesRespond(to: NSSelectorFromString(processIdentifierKey))
    }

    /// The pid of this page's WebContent process, or nil if WebKit doesn't say or the page has none yet.
    public var wispWebProcessID: pid_t? {
        guard responds(to: NSSelectorFromString(Self.processIdentifierKey)),
              let number = value(forKey: Self.processIdentifierKey) as? NSNumber else { return nil }
        let pid = number.int32Value
        return pid > 0 ? pid : nil
    }
}
