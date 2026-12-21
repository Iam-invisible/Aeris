import Foundation

/// Decides which links stay inside a web app's window. Pages on the app's own site (any subdomain) stay; anything
/// else opens in the main browser, so the app window doesn't turn into a general browser.
public enum WebAppScope {
    /// True for http(s) pages on the same registrable site as the app's start page, and for about:blank (used by
    /// pop-ups before they navigate).
    public static func isInside(_ url: URL, app: WebApp) -> Bool {
        if url.scheme?.lowercased() == "about", url.absoluteString.lowercased() == "about:blank" { return true }
        guard let appSite = app.site, let host = LoginSite.host(of: url) else { return false }
        return LoginSite.site(forHost: host) == appSite
    }
}
