import AppKit
import BrowserCore
import WebKit

/// Resolve once and open only the approved application. Sending a URL to the system
/// without naming the app would let a changed default handler receive it instead.
@MainActor
enum ExternalAppLinks {
    static func request(_ url: URL, from webView: WKWebView, action: WKNavigationAction, restoring: Bool) async {
        guard let window = webView.window,
              ExternalAppLinkPolicy.mayAsk(
                for: url, linkActivated: action.navigationType == .linkActivated,
                mainFrame: action.sourceFrame.isMainFrame && (action.targetFrame?.isMainFrame ?? true),
                visible: window.isKeyWindow && !webView.isHiddenOrHasHiddenAncestor, restoring: restoring),
              let present = PageDialogs.present,
              let handler = NSWorkspace.shared.urlForApplication(toOpen: url)?.resolvingSymlinksInPath(),
              ExternalAppLinkPolicy.allowsHandler(bundleID: Bundle(url: handler)?.bundleIdentifier,
                                                  appName: handler.lastPathComponent) else { return }

        let page = webView.url
        let name = handler.deletingPathExtension().lastPathComponent
        let site = page?.host() ?? "This page"
        let dialog = PageDialog(kind: .confirm, title: "Open \(name)?",
                                message: "\(site) wants to open a link in another app.")
        guard await present(dialog, window) != nil, !Task.isCancelled,
              webView.window === window, window.isKeyWindow, !webView.isHiddenOrHasHiddenAncestor,
              webView.url == page else { return }
        _ = try? await NSWorkspace.shared.open([url], withApplicationAt: handler, configuration: NSWorkspace.OpenConfiguration())
    }
}
