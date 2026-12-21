import AppKit
import WebKit

public extension WKWebView {
    /// Opens the Web Inspector for this page, the same one "Inspect Element" opens.
    ///
    /// Why: Dev places offer the inspector from the command bar and on localhost, and WebKit has no public call
    /// to open it (only `isInspectable`, which Wisp already sets). This uses the private `_inspector` object's
    /// `show`, checked with `responds(to:)` at each step; when either is missing it returns false and the caller
    /// points people to right-click ▸ Inspect Element instead. See DECISIONS.md "Places".
    @discardableResult
    func showWebInspector() -> Bool {
        let getter = NSSelectorFromString("_inspector")
        guard responds(to: getter), let inspector = perform(getter)?.takeUnretainedValue() as? NSObject else {
            return false
        }
        let show = NSSelectorFromString("show")
        guard inspector.responds(to: show) else { return false }
        inspector.perform(show)
        return true
    }
}
