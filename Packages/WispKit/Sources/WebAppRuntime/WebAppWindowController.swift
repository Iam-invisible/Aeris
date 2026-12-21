import AppKit
import BrowserCore
import WebKit

/// The web app's window: one page, no tabs. Links to other sites open in Wisp; sign-in popups open in a
/// small child window so they can talk to the page that opened them. The page title's unread count
/// ("(3) Inbox") becomes the Dock badge.
@MainActor
final class WebAppWindowController: NSWindowController, NSWindowDelegate {
    let webView: WKWebView
    private let app: WebApp
    private var observations: [NSKeyValueObservation] = []
    private var popups: [WebAppPopup] = []
    private let downloads = WebAppDownloads()

    init(name: String, startURL: URL) {
        app = WebApp(id: UUID(), name: name, startURL: startURL, created: Date())
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.applicationNameForUserAgent = Self.userAgentSuffix
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = name
        window.tabbingMode = .disallowed
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.center()
        // Each web app remembers its own window size and place.
        window.setFrameAutosaveName("WebAppWindow")
        super.init(window: window)
        window.delegate = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        observations = [
            webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
                MainActor.assumeIsolated { self?.titleChanged(webView.title ?? "") }
            },
        ]
        webView.load(URLRequest(url: startURL))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func titleChanged(_ title: String) {
        window?.subtitle = title == app.name ? "" : title
        NSApp.dockTile.badgeLabel = BadgeCount.label(BadgeCount.from(title: title))
    }

    // MARK: Menu actions

    @objc func copyLink(_ sender: Any?) {
        guard let url = webView.url else { return }
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(url.absoluteString, forType: .string)
    }

    @objc func zoomIn(_ sender: Any?) { webView.pageZoom = min(webView.pageZoom + 0.1, 3) }
    @objc func zoomOut(_ sender: Any?) { webView.pageZoom = max(webView.pageZoom - 0.1, 0.5) }
    @objc func actualSize(_ sender: Any?) { webView.pageZoom = 1 }

    // Back, Forward and Reload in the View menu go to the web view itself.
    override func supplementalTarget(forAction action: Selector, sender: Any?) -> Any? {
        if [#selector(WKWebView.goBack(_:)), #selector(WKWebView.goForward(_:)), #selector(WKWebView.reload(_:))]
            .contains(action) { return webView }
        return super.supplementalTarget(forAction: action, sender: sender)
    }

    /// Like Wisp's: the installed Safari's version, so sites don't treat the app as an unknown browser.
    private static let userAgentSuffix: String = {
        let info = NSDictionary(contentsOf: URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist"))
        let version = info?["CFBundleShortVersionString"] as? String ?? "26.0"
        return "Version/\(version) Safari/605.1.15"
    }()

    fileprivate func closePopup(_ popup: WebAppPopup) {
        popups.removeAll { $0 === popup }
    }
}

extension WebAppWindowController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        guard let url = navigationAction.request.url else { return (.allow, preferences) }
        if navigationAction.shouldPerformDownload { return (.download, preferences) }
        let scheme = url.scheme?.lowercased() ?? ""
        if !["http", "https", "about", "data", "blob", "javascript"].contains(scheme) {
            NSWorkspace.shared.open(url)
            return (.cancel, preferences)
        }
        // Another site's page, clicked in the main frame, belongs in the browser. Redirects (sign-in flows)
        // and iframes stay.
        if navigationAction.navigationType == .linkActivated, navigationAction.targetFrame?.isMainFrame ?? true,
           !WebAppScope.isInside(url, app: app) || navigationAction.modifierFlags.contains(.command) {
            WebAppLinks.openInBrowser(url)
            return (.cancel, preferences)
        }
        return (.allow, preferences)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async
        -> WKNavigationResponsePolicy {
        navigationResponse.canShowMIMEType ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        downloads.track(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        downloads.track(download)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

extension WebAppWindowController: WKUIDelegate {
    /// target=_blank links to another site go to the browser; window.open() (sign-in popups) gets a small
    /// window that keeps its link to this page.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, navigationAction.navigationType == .linkActivated {
            if WebAppScope.isInside(url, app: app) {
                webView.load(navigationAction.request)
            } else {
                WebAppLinks.openInBrowser(url)
            }
            return nil
        }
        let popup = WebAppPopup(configuration: configuration, features: windowFeatures, parent: window) { [weak self] popup in
            self?.closePopup(popup)
        }
        popups.append(popup)
        return popup.webView
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        return await panel.begin() == .OK ? panel.urls : nil
    }
}

/// A window opened by the page (usually a sign-in popup). Closes itself when the page calls window.close().
@MainActor
final class WebAppPopup: NSObject, WKUIDelegate, NSWindowDelegate {
    let webView: WKWebView
    private let window: NSWindow
    private let onClose: (WebAppPopup) -> Void

    init(configuration: WKWebViewConfiguration, features: WKWindowFeatures, parent: NSWindow?,
         onClose: @escaping (WebAppPopup) -> Void) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        let size = NSSize(width: features.width?.doubleValue ?? 520, height: features.height?.doubleValue ?? 640)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
        self.onClose = onClose
        super.init()
        window.isReleasedWhenClosed = false
        window.contentView = webView
        window.delegate = self
        webView.uiDelegate = self
        if let parent {
            let frame = parent.frame
            window.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
        } else {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
    }

    func webViewDidClose(_ webView: WKWebView) {
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        onClose(self)
    }
}
