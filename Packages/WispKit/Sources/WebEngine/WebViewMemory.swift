import WebKit

/// Lets go of memory WebKit keeps "just in case": the pages a tab keeps for instant Back/Forward, and the
/// spare page processes it keeps for reuse.
///
/// Why: a tab that has been to a few sites can hold several whole extra pages (a cross-site one often in its own
/// suspended WebContent process) on top of the page you see. Dropping them from tabs you aren't looking at only
/// makes a later Back reload instead of being instant. WebKit only offers this as private API
/// (`-[WKWebView _clearBackForwardCache]`, `-[WKProcessPool _clearWebProcessCache]`), so each call sits behind
/// a `responds(to:)` check and does nothing on a WebKit without it. See DECISIONS.md "Light sleep".
extension WKWebView {
    private static let clearBackForwardCacheSelector = NSSelectorFromString("_clearBackForwardCache")
    private static let clearProcessCacheSelector = NSSelectorFromString("_clearWebProcessCache")

    /// Drops this tab's cached Back/Forward pages (its history list stays). Returns false if WebKit can't.
    @discardableResult
    public func wispDropCachedPages() -> Bool {
        guard responds(to: Self.clearBackForwardCacheSelector) else { return false }
        perform(Self.clearBackForwardCacheSelector)
        return true
    }

    /// Ends the spare page processes WebKit keeps for reuse (shared by every tab). For memory pressure.
    @discardableResult
    public func wispClearSpareProcesses() -> Bool {
        let pool = configuration.processPool
        guard pool.responds(to: Self.clearProcessCacheSelector) else { return false }
        pool.perform(Self.clearProcessCacheSelector)
        return true
    }
}
