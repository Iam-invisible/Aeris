import AppKit
import BrowserCore
import WebKit

/// Things a tab's web view asks its window to do.
@MainActor
public protocol TabWebControllerDelegate: AnyObject {
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool)
    /// target=_blank links and window.open(). Must return a web view built from `configuration`.
    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView?
    func tabControllerDidRequestClose(_ controller: TabWebController)
    /// URL/title changed or a page finished loading, so the session should be saved.
    func tabControllerStateDidChange(_ controller: TabWebController)
    /// A page was actually shown (full load or in-page navigation). Not called for error pages.
    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool)
    /// The page reported a (new) title after it was visited.
    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL)
    /// A clicked link that could open in Peek (a floating preview). Return true if the window opened it
    /// there; the tab then stays where it is. `shiftClicked` is an explicit request for Peek.
    func tabController(_ controller: TabWebController, peekAt url: URL, shiftClicked: Bool) -> Bool
    /// The title, address or loading state changed (for extensions' tab events).
    func tabControllerPropertiesDidChange(_ controller: TabWebController)
    /// A new page started showing in the main frame (page-scoped state was just reset).
    func tabControllerDidCommitPage(_ controller: TabWebController)
    /// A page (not an error page) finished loading: features can look at it now.
    func tabControllerDidFinishPage(_ controller: TabWebController)
    /// Ask the current owner, including after a live tab moves to another window.
    func tabController(_ controller: TabWebController, decide request: SitePermissionRequest,
                       in webView: WKWebView) async -> Bool?
    /// The tab got a web view (first shown, or woken from sleep). Popups and prerenders included.
    func tabController(_ controller: TabWebController, didCreate webView: WKWebView)
    /// The tab's web view is about to go away (tab closed or put to sleep).
    func tabController(_ controller: TabWebController, willTearDown webView: WKWebView)
}

public extension TabWebControllerDelegate {
    func tabController(_ controller: TabWebController, peekAt url: URL, shiftClicked: Bool) -> Bool { false }
    func tabControllerPropertiesDidChange(_ controller: TabWebController) {}
    func tabControllerDidCommitPage(_ controller: TabWebController) {}
    func tabControllerDidFinishPage(_ controller: TabWebController) {}
    func tabController(_ controller: TabWebController, decide request: SitePermissionRequest,
                       in webView: WKWebView) async -> Bool? { nil }
    func tabController(_ controller: TabWebController, didCreate webView: WKWebView) {}
    func tabController(_ controller: TabWebController, willTearDown webView: WKWebView) {}
}

/// Owns one tab's `WKWebView` and mirrors its state into the `BrowserTab` model.
/// The web view (and its WebContent process) is only created by `ensureWebView()`, when the tab is shown.
@MainActor
public final class TabWebController: NSObject {
    public let tab: BrowserTab
    public let profile: WebProfile
    public weak var delegate: TabWebControllerDelegate?
    public private(set) var webView: WKWebView?

    private var popupConfiguration: WKWebViewConfiguration?
    private var observations: [NSKeyValueObservation] = []
    private var faviconHost: String?
    /// Whether WebKit may be holding earlier pages of this tab for instant Back/Forward (see `dropCachedPages`).
    private var mayHaveCachedPages = false
    /// Set when the address was typed in the command bar; history ranks typed pages higher.
    public var nextVisitIsTyped = false
    /// The URL our own error page is showing, so it isn't recorded in history.
    var errorPageURL: URL?
    /// True while a restored back/forward list reloads its page (session restore or waking from sleep),
    /// so that reload isn't counted as a new history visit.
    private var isRestoringState = false
    private var wakeTimeout: Task<Void, Never>?
    /// A hidden page loaded ahead of time for the command bar. It records no history until it's adopted.
    public private(set) var isPrerender = false
    /// HTTPS-only decisions for this tab's page loads.
    private var httpsOnly = HTTPSOnlyState()
    /// The page in the tab now, unlike `webView.url`, which changes as soon as the next one starts loading.
    private var committedURL: URL?
    /// Gives up on an HTTPS attempt that gets no answer (a firewalled port can take a minute to fail).
    private var upgradeTimeout: Task<Void, Never>?
    /// The `http://` address the "not secure" page is offering, and the one-time token its link carries,
    /// so no other page can use our internal link to switch HTTPS-only off for a site.
    private var httpFallback: (url: URL, token: String)?
    /// The address focus mode's "blocked" page stands in for, and its "Open anyway" link's one-time token.
    var focusBlocked: (url: URL, token: String)?
    /// True while the tab shows focus mode's or a site limit's page instead of the site.
    public var isShowingFocusBlock: Bool { focusBlocked != nil && webView?.url == focusBlocked?.url }
    static let internalScheme = "wisp-internal"
    /// Wisp has kept what's typed on this page (Settings: keep what you type), so text in ordinary fields doesn't
    /// stop the tab from sleeping: it's offered back when the page is next shown. Reset for each new page.
    public var keepsTypedText = false

    public init(tab: BrowserTab, profile: WebProfile, popupConfiguration: WKWebViewConfiguration? = nil) {
        self.tab = tab
        self.profile = profile
        self.popupConfiguration = popupConfiguration
        super.init()
    }

    // MARK: Lifecycle

    @discardableResult
    public func ensureWebView() -> WKWebView {
        if let webView { return webView }
        let isPopup = popupConfiguration != nil
        let webView = profile.makeWebView(configuration: popupConfiguration)
        popupConfiguration = nil
        webView.navigationDelegate = self
        webView.uiDelegate = self
        self.webView = webView
        observe(webView)
        delegate?.tabController(self, didCreate: webView)

        if tab.isSleeping {
            tab.isSleeping = false
            // The page card or hover path stages the JPEG before mounting. Other callers (e.g. a
            // programmatic wake) must not block the main thread waiting on the disk queue.
            tab.isWaking = tab.sleepSnapshot != nil
            if tab.isWaking {
                scheduleWakeTimeout()
            } else if tab.sleepSnapshotIsStored {
                Task { [weak self, weak webView] in
                    guard let self else { return }
                    let data = await SleepSnapshotStore.shared.readAsync(for: self.tab.id)
                    guard let webView, self.webView === webView, self.tab.sleepSnapshotIsStored, let data else { return }
                    self.tab.sleepSnapshot = data
                    self.tab.isWaking = true
                    self.scheduleWakeTimeout()
                }
            }
        }
        if let state = tab.pendingInteractionState {
            tab.pendingInteractionState = nil
            isRestoringState = true
            webView.interactionState = state
        } else if !isPopup, let url = tab.url {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    /// Frees the web view and its process. Used when a tab closes (and by tab sleep in phase 2).
    public func tearDown() {
        if let webView {
            delegate?.tabController(self, willTearDown: webView)
            tab.pendingInteractionState = webView.interactionState as? Data
            webView.stopLoading()
            webView.navigationDelegate = nil
            webView.uiDelegate = nil
            webView.removeFromSuperview()
        }
        observations.removeAll()
        webView = nil
    }

    // MARK: Pre-render

    /// Starts loading `url` in a web view that isn't on screen yet. `size` gives the page a realistic
    /// layout width so it doesn't have to re-lay out when shown.
    public static func prerender(_ url: URL, profile: WebProfile, size: CGSize) -> TabWebController {
        let controller = TabWebController(tab: BrowserTab(url: url), profile: profile)
        controller.isPrerender = true
        // ensureWebView() starts loading `tab.url`.
        controller.ensureWebView().frame = CGRect(origin: .zero, size: size)
        return controller
    }

    /// The user picked the pre-rendered page: from now on it's a normal tab. A page that already finished
    /// loading is recorded in history now (its `didFinish` was skipped while hidden).
    public func adoptPrerender(delegate: TabWebControllerDelegate, typed: Bool) {
        isPrerender = false
        self.delegate = delegate
        if let webView { delegate.tabController(self, didCreate: webView) }
        if let webView, !webView.isLoading, let url = webView.url, url != errorPageURL {
            nextVisitIsTyped = typed
            recordVisit(url)
            delegate.tabControllerDidFinishPage(self)
        } else {
            nextVisitIsTyped = typed
        }
        delegate.tabControllerStateDidChange(self)
    }

    // MARK: Sleep

    /// Whether the page is doing something that sleeping would interrupt: playing audio, using the camera
    /// or microphone, full screen, or holding text the user typed but hasn't submitted.
    public func isBusy() async -> Bool {
        guard let webView else { return false }
        if webView.cameraCaptureState != .none || webView.microphoneCaptureState != .none { return true }
        if webView.fullscreenState != .notInFullscreen { return true }
        let playing = await withCheckedContinuation { continuation in
            webView.requestMediaPlaybackState { continuation.resume(returning: $0 == .playing) }
        }
        if playing { return true }
        // Runs in our own content world, so the page can't see or tamper with it.
        let value = try? await webView.callAsyncJavaScript(Self.unsavedTextScript, arguments: ["kept": keepsTypedText],
                                                           contentWorld: .defaultClient)
        return (value as? Bool) ?? false
    }

    /// Text typed but not sent. With `kept`, fields whose text Wisp keeps don't count; fields it never keeps
    /// (one-time codes, card numbers and the like, by name) still do.
    private static let unsavedTextScript = """
    const skip = new Set(['hidden','submit','button','checkbox','radio','password','search','file','image','reset','range','color']);
    const secret = /pass|pwd|otp|one-?time|2fa|mfa|totp|verif|cvv|cvc|csc|card|cc-?num|iban|ssn|secret|token|\\bpin\\b/i;
    const keeps = e => kept && !secret.test([e.name, e.id, e.getAttribute('aria-label'), e.getAttribute('placeholder')].join(' '))
      && !/\\boff\\b|one-time-code|\\bcc-/.test((e.getAttribute('autocomplete') || '').toLowerCase());
    for (const e of document.querySelectorAll('textarea, input')) {
      if (skip.has((e.type || '').toLowerCase())) continue;
      if (e.value && e.value !== e.defaultValue && !keeps(e)) return true;
    }
    const a = document.activeElement;
    return !!(a && a.isContentEditable && a.textContent.trim().length > 0 && !kept);
    """

    /// Light sleep: drops the earlier pages WebKit keeps for instant Back/Forward, keeping the page itself (and
    /// the history list) as it is. Free when there's nothing cached, so it's safe to call on every pass.
    public func dropCachedPages() {
        guard mayHaveCachedPages, let webView else { return }
        mayHaveCachedPages = false
        webView.wispDropCachedPages()
    }

    /// Ends WebKit's spare page processes (shared by all tabs). For memory pressure.
    public func clearSpareProcesses() {
        webView?.wispClearSpareProcesses()
    }

    /// Puts the tab to sleep: keeps a small snapshot and the back/forward list, then frees the web view and
    /// its WebContent process. `stillAllowed` is checked after the (async) snapshot, in case the user switched
    /// to this tab meanwhile. Returns whether the tab is now asleep.
    @discardableResult
    public func sleep(allowSnapshot: Bool = true, stillAllowed: () -> Bool) async -> Bool {
        guard let webView, !tab.isSleeping, !tab.isLoading else { return false }
        let snapshot = allowSnapshot ? await Self.snapshotJPEG(of: webView) : nil
        guard self.webView === webView, !tab.isLoading, stillAllowed() else { return false }
        finishWaking()
        if let snapshot, !profile.isPrivate {
            // Kept on disk while asleep, so sleeping tabs don't hold their pictures in Wisp's memory.
            SleepSnapshotStore.shared.save(snapshot, for: tab.id)
            tab.sleepSnapshotIsStored = true
            tab.sleepSnapshot = nil
        } else {
            tab.sleepSnapshot = snapshot
        }
        tearDown()
        tab.isSleeping = true
        tab.isLoading = false
        tab.estimatedProgress = 0
        return true
    }

    /// The visible page at half resolution, JPEG-compressed (typically 50–200 KB instead of several MB).
    private static func snapshotJPEG(of webView: WKWebView) async -> Data? {
        guard webView.bounds.width > 0 else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.afterScreenUpdates = false
        configuration.snapshotWidth = NSNumber(value: Double(webView.bounds.width))
        guard let image = try? await webView.takeSnapshot(configuration: configuration),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let pixels = cgImage // CGImage is Sendable (immutable), so it can go to a background task.
        return await Task.detached(priority: .utility) {
            let width = max(pixels.width / 2, 1), height = max(pixels.height / 2, 1)
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            context.interpolationQuality = .medium
            context.draw(pixels, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let small = context.makeImage() else { return nil }
            return NSBitmapImageRep(cgImage: small).representation(using: .jpeg, properties: [.compressionFactor: 0.65])
        }.value
    }

    private func scheduleWakeTimeout() {
        wakeTimeout?.cancel()
        wakeTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.finishWaking()
        }
    }

    /// The page has painted (or we gave up waiting): drop the snapshot cover and its memory.
    private func finishWaking() {
        wakeTimeout?.cancel()
        wakeTimeout = nil
        if tab.sleepSnapshotIsStored {
            tab.sleepSnapshotIsStored = false
            SleepSnapshotStore.shared.remove(for: tab.id)
        }
        guard tab.isWaking || tab.sleepSnapshot != nil else { return }
        tab.isWaking = false
        tab.sleepSnapshot = nil
    }

    /// The archived back/forward list for session restore, live or pending.
    public var interactionStateData: Data? {
        (webView?.interactionState as? Data) ?? tab.pendingInteractionState
    }

    // MARK: Navigation

    public func load(_ url: URL) {
        tab.url = url
        httpsOnly.reset()
        // A new web view starts loading `tab.url` by itself; loading again would start the page twice.
        if webView == nil, tab.pendingInteractionState == nil, popupConfiguration == nil {
            ensureWebView()
        } else {
            ensureWebView().load(URLRequest(url: url))
        }
    }

    public func goBack() { webView?.goBack() }
    public func goForward() { webView?.goForward() }
    public func reload() { webView?.reload() }
    public func reloadFromOrigin() { webView?.reloadFromOrigin() }
    public func stopLoading() { webView?.stopLoading() }

    private static let zoomSteps: [CGFloat] = [0.5, 0.67, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    public func zoom(by direction: Int) {
        guard let webView else { return }
        guard direction != 0 else { webView.pageZoom = 1; return }
        let current = webView.pageZoom
        let next = direction > 0
            ? Self.zoomSteps.first { $0 > current + 0.01 }
            : Self.zoomSteps.last { $0 < current - 0.01 }
        if let next { webView.pageZoom = next }
    }

    // MARK: State mirroring

    private func observe(_ webView: WKWebView) {
        func sync<Value>(_ keyPath: KeyPath<WKWebView, Value>) -> NSKeyValueObservation {
            webView.observe(keyPath, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.syncFromWebView() }
            }
        }
        observations = [
            sync(\.title), sync(\.url), sync(\.estimatedProgress), sync(\.isLoading),
            sync(\.canGoBack), sync(\.canGoForward),
        ]
    }

    private func syncFromWebView() {
        guard let webView else { return }
        let urlChanged = webView.url != nil && webView.url != tab.url
        let before = (tab.title, tab.isLoading)
        if let url = webView.url { tab.url = url }
        if let title = webView.title, !title.isEmpty, title != tab.title {
            tab.title = title
            if let url = webView.url, url != errorPageURL, !webView.isLoading {
                delegate?.tabController(self, didUpdateTitle: title, for: url)
            }
        }
        tab.isLoading = webView.isLoading
        tab.estimatedProgress = webView.estimatedProgress
        tab.canGoBack = webView.canGoBack
        tab.canGoForward = webView.canGoForward
        if urlChanged || before != (tab.title, tab.isLoading) { delegate?.tabControllerPropertiesDidChange(self) }
        if urlChanged {
            if let host = webView.url?.host(), host != faviconHost {
                tab.favicon = FaviconLoader.shared.cached(host: host) ?? tab.favicon
            }
            // Same-document navigation (single-page apps change the URL without a full load).
            if !webView.isLoading, let url = webView.url { recordVisit(url) }
            delegate?.tabControllerStateDidChange(self)
        }
    }

    private func recordVisit(_ url: URL) {
        guard !isPrerender else { return }
        let typed = nextVisitIsTyped
        nextVisitIsTyped = false
        delegate?.tabController(self, didVisit: url, title: webView?.title ?? "", typed: typed)
    }

    private func refreshFavicon() {
        guard let webView, let pageURL = webView.url, let host = pageURL.host(), host != faviconHost else { return }
        faviconHost = host
        if let cached = FaviconLoader.shared.cached(host: host) {
            tab.favicon = cached
        }
        Task { @MainActor [weak self, weak webView] in
            guard let webView else { return }
            let candidates = await PageIcons.candidates(in: webView, for: pageURL)
            guard self?.webView === webView, self?.tab.url?.host() == host else { return }
            let image = await FaviconLoader.shared.load(candidates: candidates, host: host,
                                                        through: self?.profile.proxiedSession)
            if let image, self?.tab.url?.host() == host { self?.tab.favicon = image }
        }
    }

    private func showErrorPage(for error: NSError, url: URL?) {
        if Self.isInterruption(error) { return }
        guard let webView, let url = url ?? (error.userInfo[NSURLErrorFailingURLErrorKey] as? URL) else { return }
        let host = (url.host() ?? url.absoluteString).htmlEscaped
        let message = (Self.proxyMessage(for: error, proxy: profile.proxy) ?? error.localizedDescription).htmlEscaped
        let html = WispPageTemplate.page(
            title: "Can't open \(url.host() ?? url.absoluteString)", heading: "Can't open this page",
            body: "<p>\(message)</p><p><b>\(host)</b></p>" + Self.proxyHint(profile.proxy),
            actions: #"<button onclick="location.reload()">Try again</button>"#)
        errorPageURL = url
        webView.loadSimulatedRequest(URLRequest(url: url), responseHTML: html)
    }

    /// Through a proxy, WebKit's own words mislead: a proxy that's off reads as "Could not connect to the server",
    /// and a site the proxy couldn't reach as "bad URL". Nil when there's no proxy or nothing better to say.
    static func proxyMessage(for error: NSError, proxy: ProxyServer?) -> String? {
        guard proxy != nil, error.domain == NSURLErrorDomain else { return nil }
        switch error.code {
        case NSURLErrorCannotConnectToHost: return "Couldn't connect to your proxy."
        case NSURLErrorBadURL: return "Your proxy couldn't reach this site."
        default: return nil
        }
    }

    /// When pages here go through a proxy, a failed page is often the proxy being off, so the error says so.
    static func proxyHint(_ proxy: ProxyServer?) -> String {
        guard let proxy else { return "" }
        let check = proxy.isTorBrowser
            ? "If other sites don't open either, check that Tor Browser is open and connected."
            : "If other sites don't open either, check that the proxy is running."
        return "<p>Pages here go through your proxy (\(proxy.summary.htmlEscaped)). \(check)</p>"
    }

    /// Cancelled loads (-999) and policy changes such as downloads or our own redirects (WebKit error 102)
    /// aren't real failures.
    private static func isInterruption(_ error: NSError) -> Bool {
        error.code == NSURLErrorCancelled || (error.domain == "WebKitErrorDomain" && error.code == 102)
    }

    // MARK: HTTPS-only

    private func scheduleUpgradeTimeout(for http: URL) {
        upgradeTimeout?.cancel()
        upgradeTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, self.httpsOnly.pending == http else { return }
            self.httpsOnly.reset()
            self.webView?.stopLoading()
            self.showHTTPFallback(for: http)
        }
    }

    /// The warning shown instead of a page that can't be opened over HTTPS. "Continue" goes through
    /// `wisp-internal://continue-http/<token>`, which only this page knows.
    func showHTTPFallback(for url: URL) {
        guard let webView else { return }
        upgradeTimeout?.cancel()
        let token = UUID().uuidString
        httpFallback = (url, token)
        let host = (url.host() ?? url.absoluteString).htmlEscaped
        let back = webView.canGoBack ? #"<button onclick="history.back()">Go back</button>"# : ""
        let html = WispPageTemplate.page(
            title: "Not secure: \(url.host() ?? url.absoluteString)", heading: "This site doesn't offer a secure connection",
            body: """
            <p><b>\(host)</b> didn't answer over HTTPS. If you continue, people on your network could see or
            change what you send and receive there.</p>
            """,
            actions: back + #"<a id="continue" href="\#(Self.internalScheme)://continue-http/\#(token)">Continue to the site (not secure)</a>"#,
            mark: "🔓")
        errorPageURL = url
        webView.loadSimulatedRequest(URLRequest(url: url), responseHTML: html)
    }

    private func handleInternalLink(_ url: URL, in webView: WKWebView) {
        if url.host() == "focus-allow" {
            handleFocusAllow(url, in: webView)
            return
        }
        guard url.host() == "continue-http", let fallback = httpFallback, url.lastPathComponent == fallback.token,
              webView.url == fallback.url, let host = fallback.url.host()?.lowercased() else { return }
        httpFallback = nil
        profile.httpAllowedHosts.insert(host)
        webView.load(URLRequest(url: fallback.url))
    }
}

// MARK: - WKNavigationDelegate

extension TabWebController: WKNavigationDelegate {
    /// `webkit-extension` is extension pages (options, popups, new tab pages); WebKit serves them itself.
    private static let webSchemes: Set<String> = ["http", "https", "about", "data", "blob", "file", "javascript",
                                                  "webkit-extension"]

    public func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                        preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        // Set every time, so changing the setting reaches open tabs on their next page load.
        GlobalPrivacyControl.apply(profile.sendsPrivacySignal, to: preferences)
        guard let url = navigationAction.request.url else { return (.allow, preferences) }
        if url.scheme?.lowercased() == Self.internalScheme {
            handleInternalLink(url, in: webView)
            return (.cancel, preferences)
        }

        // Restored tabs, redirects and hidden pages must never launch another application.
        if let scheme = url.scheme?.lowercased(), !Self.webSchemes.contains(scheme) {
            if !isPrerender, !navigationAction.shouldPerformDownload {
                await ExternalAppLinks.request(url, from: webView, action: navigationAction, restoring: isRestoringState)
            }
            return (.cancel, preferences)
        }
        if navigationAction.shouldPerformDownload { return (.download, preferences) }
        // ⌘-click opens in a background tab; ⌘⇧-click opens and switches to it.
        let flags = navigationAction.modifierFlags
        if navigationAction.navigationType == .linkActivated, flags.contains(.command) {
            delegate?.tabController(self, openInNewTab: LinkCleaner.clean(url) ?? url, inBackground: !flags.contains(.shift))
            return (.cancel, preferences)
        }
        // ⇧-click (or a pinned tab's link to another site, if the window says so) opens in Peek.
        if navigationAction.navigationType == .linkActivated, navigationAction.targetFrame?.isMainFrame ?? true,
           ["http", "https"].contains(url.scheme?.lowercased()),
           delegate?.tabController(self, peekAt: LinkCleaner.clean(url) ?? url,
                                   shiftClicked: flags.contains(.shift)) == true {
            return (.cancel, preferences)
        }
        if navigationAction.targetFrame?.isMainFrame ?? true {
            if url != errorPageURL, let block = FocusBlocking.check?(url) {
                showFocusBlocked(url, block: block)
                return (.cancel, preferences)
            }
            if let cleaned = cleanedLink(for: navigationAction) {
                webView.load(URLRequest(url: cleaned))
                return (.cancel, preferences)
            }
            // Our own error pages load at the address that failed; they mustn't be upgraded themselves.
            if profile.httpsOnly, url != errorPageURL {
                switch httpsOnly.decide(url, allowedHosts: profile.httpAllowedHosts) {
                case .allow:
                    break
                case .upgrade(let secure):
                    webView.load(URLRequest(url: secure))
                    scheduleUpgradeTimeout(for: url)
                    return (.cancel, preferences)
                case .fallback(let http):
                    showHTTPFallback(for: http)
                    return (.cancel, preferences)
                }
            }
            SiteHardeningWebKit.apply(profile.hardening.level(for: url), to: preferences)
            profile.applyShields(for: url, to: webView)
        }
        return (.allow, preferences)
    }

    /// The same page without tracking parameters, for page loads that carry them. Reloads and back/forward
    /// keep their URL (the page is already open), and only plain GET loads are restarted.
    private func cleanedLink(for action: WKNavigationAction) -> URL? {
        guard profile.cleansLinks, let url = action.request.url,
              action.navigationType != .reload, action.navigationType != .backForward,
              (action.request.httpMethod ?? "GET") == "GET", action.request.httpBody == nil else { return nil }
        return LinkCleaner.clean(url)
    }

    public func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if webView.backForwardList.backItem != nil || webView.backForwardList.forwardItem != nil {
            mayHaveCachedPages = true
        }
        committedURL = webView.url
        tab.blockedCount = 0
        tab.trackers = PageTrackers()
        tab.askedPermissions = []
        tab.readingMinutes = nil
        tab.isReaderAvailable = false
        tab.pageLanguage = nil
        tab.isAudible = false
        keepsTypedText = false
        httpsOnly.reset()
        upgradeTimeout?.cancel()
        delegate?.tabControllerDidCommitPage(self)
    }

    /// WebKit reports each content-blocker action here. This delegate method is private WebKit API
    /// (`WKNavigationDelegatePrivate`); WebKit only calls it if we implement it, and we only read the action
    /// through a `responds(to:)` check, so if a future WebKit drops or changes it the count just stays at zero.
    /// See DECISIONS.md "Shields".
    @objc(_webView:contentRuleListWithIdentifier:performedAction:forURL:)
    func webView(_ webView: WKWebView, contentRuleListWithIdentifier identifier: String,
                 performedAction action: NSObject, forURL url: URL) {
        let blockedLoad = NSSelectorFromString("blockedLoad")
        guard action.responds(to: blockedLoad), action.value(forKey: "blockedLoad") as? Bool == true else { return }
        tab.blockedCount += 1
        tab.trackers.record(url)
        if !isPrerender { profile.onBlockedRequest?(url) }
    }

    public func webView(_ webView: WKWebView,
                        decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if let http = navigationResponse.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().hasPrefix("attachment") {
            return .download
        }
        if navigationResponse.isForMainFrame {
            // The server answered over HTTPS, so an upgrade worked.
            httpsOnly.reset()
            upgradeTimeout?.cancel()
            if !navigationResponse.canShowMIMEType { return .download }
        }
        return .allow
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        DownloadManager.shared.adopt(download, from: webView)
        closeIfOnlyADownload(webView)
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        DownloadManager.shared.adopt(download, from: webView)
        closeIfOnlyADownload(webView)
    }

    /// A new tab whose very first navigation turned into a download has nothing to show,
    /// so close it like Safari and Chrome do. The download keeps going without the web view.
    private func closeIfOnlyADownload(_ webView: WKWebView) {
        guard webView.backForwardList.currentItem == nil else { return }
        delegate?.tabControllerDidRequestClose(self)
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        var isErrorPage = false
        if let url = webView.url {
            if url == errorPageURL {
                errorPageURL = nil
                isErrorPage = true
            } else if isRestoringState {
                isRestoringState = false
                nextVisitIsTyped = false
            } else {
                recordVisit(url)
            }
        }
        finishWaking()
        refreshFavicon()
        delegate?.tabControllerStateDidChange(self)
        if !isErrorPage, !isPrerender, webView.url?.scheme != Self.internalScheme { delegate?.tabControllerDidFinishPage(self) }
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                        withError error: any Error) {
        isRestoringState = false
        finishWaking()
        let error = error as NSError
        if !Self.isInterruption(error), let http = httpsOnly.failed(code: error.code) {
            showHTTPFallback(for: http)
            return
        }
        showErrorPage(for: error, url: nil)
    }

    /// A crashed page reloads itself instead of leaving a blank tab.
    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

// MARK: - WKUIDelegate

extension TabWebController: WKUIDelegate {
    public func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let background = navigationAction.modifierFlags.contains(.command) && !navigationAction.modifierFlags.contains(.shift)
        return delegate?.tabController(self, createPopupWith: configuration, inBackground: background)
    }

    public func webViewDidClose(_ webView: WKWebView) {
        delegate?.tabControllerDidRequestClose(self)
    }

    public func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                        initiatedByFrame frame: WKFrameInfo) async {
        _ = await presentDialog(.alert, message: message, frame: frame, in: webView)
    }

    /// WebKit's Swift name for `webView:requestMediaCapturePermissionForOrigin:…decisionHandler:`. Under any other name
    /// WebKit doesn't find it and shows its own prompt (it did until 2026-12-17; `SitePermissionWebTests` checks).
    public func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin,
                        initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        let permissions: Set<SitePermission> = switch type {
        case .camera: [.camera]
        case .microphone: [.microphone]
        case .cameraAndMicrophone: [.camera, .microphone]
        @unknown default: [.camera, .microphone]
        }
        return await permissionDecision(permissions, frame: frame, in: webView)
    }

    #if compiler(>=6.4)
    /// Before macOS 27 WebKit has no public way for the app to answer location requests.
    @available(macOS 27.0, *)
    public func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin,
                        initiatedBy frame: WKFrameInfo) async -> WKPermissionDecision {
        await permissionDecision([.location], frame: frame, in: webView)
    }
    #endif

    private func permissionDecision(_ permissions: Set<SitePermission>, frame: WKFrameInfo,
                                    in webView: WKWebView) async -> WKPermissionDecision {
        // Who asked comes from the frame itself. `webView.url` may already be the next page's address, and a page
        // mustn't get another site's answer by starting to load it.
        let origin = frame.securityOrigin
        let site = SitePermissions.site(scheme: origin.`protocol`, host: origin.host, port: origin.port)
        var embeddedIn: String?
        if !frame.isMainFrame {
            let page = SitePermissions.site(for: committedURL)
            if page != site || page == nil { embeddedIn = page ?? "" }
        }
        if embeddedIn == nil { tab.askedPermissions.formUnion(permissions) }
        let request = SitePermissionRequest(permissions: permissions, site: site,
                                            host: origin.host.isEmpty ? "This page" : origin.host,
                                            embeddedIn: embeddedIn, isPrivate: profile.isPrivate)
        if let allowed = await delegate?.tabController(self, decide: request, in: webView) {
            return allowed ? .grant : .deny
        }
        guard let decide = PageDialogs.decidePermission else { return .prompt }
        return await decide(request, webView.window) ? .grant : .deny
    }

    public func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                        initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await presentDialog(.confirm, message: message, frame: frame, in: webView) != nil
    }

    public func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                        defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        await presentDialog(.prompt(defaultText: defaultText ?? ""), message: prompt, frame: frame, in: webView)
    }

    public func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                        initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        let response: NSApplication.ModalResponse
        if let window = webView.window {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = panel.runModal()
        }
        return response == .OK ? panel.urls : nil
    }

    /// Shows a page's `alert()`, `confirm()` or `prompt()`: through `PageDialogs.present` (Wisp's own dialog,
    /// set by the app) when there is one, else an `NSAlert`. Returns nil for Cancel, else the typed text ("" for
    /// alert and confirm).
    private func presentDialog(_ kind: PageDialog.Kind, message: String, frame: WKFrameInfo,
                               in webView: WKWebView) async -> String? {
        let origin = frame.securityOrigin.host
        let dialog = PageDialog(kind: kind, title: origin.isEmpty ? "This page says" : "\(origin) says", message: message)
        if let present = PageDialogs.present {
            return await present(dialog, webView.window)
        }
        let alert = NSAlert()
        alert.messageText = dialog.title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        var field: NSTextField?
        if kind != .alert { alert.addButton(withTitle: "Cancel") }
        if case .prompt(let text) = kind {
            let input = NSTextField(string: text)
            input.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
            alert.accessoryView = input
            alert.window.initialFirstResponder = input
            field = input
        }
        let response: NSApplication.ModalResponse
        if let window = webView.window {
            response = await alert.beginSheetModal(for: window)
        } else {
            response = alert.runModal()
        }
        return response == .alertFirstButtonReturn ? (field?.stringValue ?? "") : nil
    }
}

/// A page's `alert()`, `confirm()` or `prompt()`, for the app to show in its own style.
public struct PageDialog: Sendable {
    public enum Kind: Sendable, Equatable {
        case alert, confirm
        case prompt(defaultText: String)
    }

    public let kind: Kind
    /// "example.com says".
    public let title: String
    public let message: String
}

/// How pages' dialogs are shown. Nil (the default) uses `NSAlert`; the app sets it to draw Wisp's dialog in the
/// tab's window. Returns nil for Cancel, else the text typed ("" for alert and confirm).
@MainActor
public enum PageDialogs {
    public static var present: ((PageDialog, NSWindow?) async -> String?)?
    /// Decides whether a site may use the camera, microphone or location, asking if it has to.
    /// Nil leaves it to WebKit's own prompt.
    public static var decidePermission: ((SitePermissionRequest, NSWindow?) async -> Bool)?
}

extension String {
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

