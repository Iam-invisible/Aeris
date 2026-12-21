import AppKit
import WebKit

/// What a blocked site shows instead of the page: focus mode's reminder, or a daily site limit that ran out.
public struct FocusBlock: Sendable, Equatable {
    public var icon: String
    public var title: String
    public var message: String
    /// The link under the message ("Open anyway", "Five more minutes").
    public var allowTitle: String

    public init(icon: String, title: String, message: String, allowTitle: String) {
        self.icon = icon
        self.title = title
        self.message = message
        self.allowTitle = allowTitle
    }
}

/// Focus mode's site blocking and daily site limits, app-wide. Shell sets `check` while a focus session blocks
/// distracting sites or a site limit is set; every tab asks it before loading a page in its main frame. Nil (the
/// default) costs one optional check per navigation.
@MainActor
public enum FocusBlocking {
    /// Returns what to show instead of the page, or nil to load it.
    public static var check: ((URL) -> FocusBlock?)?
    /// The link on the blocked page: the site opens (for the rest of the session, or for five more minutes).
    public static var allow: ((URL) -> Void)?
}

extension TabWebController {
    /// The page shown instead of a blocked site. The link goes through a one-time internal address.
    func showFocusBlocked(_ url: URL, block: FocusBlock) {
        guard let webView else { return }
        let token = UUID().uuidString
        focusBlocked = (url, token)
        let back = webView.canGoBack ? #"<button onclick="history.back()">Go back</button>"# : ""
        let html = WispPageTemplate.page(
            title: block.title, heading: block.title, body: "<p>\(block.message.htmlEscaped)</p>",
            actions: back + #"<a href="\#(Self.internalScheme)://focus-allow/\#(token)">\#(block.allowTitle.htmlEscaped)</a>"#,
            mark: block.icon)
        errorPageURL = url
        webView.loadSimulatedRequest(URLRequest(url: url), responseHTML: html)
    }

    func handleFocusAllow(_ url: URL, in webView: WKWebView) {
        guard let blocked = focusBlocked, url.lastPathComponent == blocked.token, webView.url == blocked.url else { return }
        focusBlocked = nil
        FocusBlocking.allow?(blocked.url)
        errorPageURL = nil
        webView.load(URLRequest(url: blocked.url))
    }
}
