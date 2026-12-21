import AppKit
import BrowserCore
import DesignSystem
import WebEngine
import WebKit

/// The side apps in one window: each docked site's page (made on its first click), which one the panel shows,
/// and which ones stay loaded after their panel closes.
///
/// Why a separate delegate from the window model: a side app isn't a tab. Its visits stay out of History, it never
/// joins the session or tab sleep, and closing it only hides the panel. Links it opens in a new window still become
/// real tabs. Made the first time an app opens, so side apps cost nothing until used.
@MainActor
@Observable
final class SideAppsHost {
    @ObservationIgnored private unowned let model: BrowserWindowModel
    /// The app the panel shows, if it's open.
    private(set) var shownID: UUID?
    /// The loaded apps' pages (title, favicon, loading), for the bar's badges and the panel's header.
    private(set) var pages: [UUID: BrowserTab] = [:]
    /// Spotify's web player while it's open from the mini player without being docked (`SideApps.spotify`).
    private(set) var extraApp: SideApp?
    /// The panel's width while its edge is dragged (saved to settings when the drag ends).
    var liveWidth: Double?
    @ObservationIgnored private var controllers: [UUID: TabWebController] = [:]
    /// Loaded apps, most recently opened first.
    @ObservationIgnored private var recent: [UUID] = []
    /// The user agent each loaded app was made with, to reload when "phone layout" changes.
    @ObservationIgnored private var phoneLayout: [UUID: Bool] = [:]

    init(model: BrowserWindowModel) {
        self.model = model
    }

    private var settings: SideAppSettings { model.settings.settings.sideApps }

    var apps: [SideApp] { settings.apps }
    var shownApp: SideApp? { shownID.flatMap(app) }

    /// A docked app, or the built-in Spotify one while it's open.
    func app(_ id: UUID) -> SideApp? {
        apps.first { $0.id == id } ?? (extraApp?.id == id ? extraApp : nil)
    }

    /// The app showing this page, if it's one of this window's side apps.
    func appID(of webView: WKWebView) -> UUID? {
        controllers.first { $0.value.webView === webView }?.key
    }
    var panelWidth: Double { liveWidth ?? settings.panelWidth(for: shownApp) }

    /// Zooms the app's page so its layout fits the panel (only Spotify's needs it; see `SideApps.pageZoom`).
    func fitToPanel(_ id: UUID) {
        guard let app = app(id), let webView = controllers[id]?.webView else { return }
        let zoom = CGFloat(SideApps.pageZoom(for: app, panelWidth: panelWidth))
        if abs(webView.pageZoom - zoom) > 0.001 { webView.pageZoom = zoom }
    }

    func isLoaded(_ id: UUID) -> Bool { controllers[id]?.webView != nil }
    func webView(for id: UUID) -> WKWebView? { controllers[id]?.webView }
    func page(for id: UUID) -> BrowserTab? { pages[id] }

    /// The unread count in the app's title ("(3) WhatsApp"), while it's loaded.
    func badge(for id: UUID) -> String? {
        pages[id].flatMap { BadgeCount.label(BadgeCount.from(title: $0.title)) }
    }

    // MARK: Showing

    /// Clicking an app: opens its panel, or closes it when it's the one showing.
    func toggle(_ app: SideApp) {
        if shownID == app.id { hide() } else { show(app) }
    }

    func show(_ app: SideApp) {
        let controller = controllers[app.id] ?? load(app)
        controller.ensureWebView()
        recent.removeAll { $0 == app.id }
        recent.insert(app.id, at: 0)
        withMotion(model.motion) { shownID = app.id }
        fitToPanel(app.id)
        trim()
        if let webView = controller.webView { model.hostWindow?.makeFirstResponder(webView) }
    }

    /// Closes the panel. The app stays loaded (it keeps getting messages) unless it's past the budget.
    func hide() {
        guard shownID != nil else { return }
        withMotion(model.motion) { shownID = nil }
        trim()
        if let webView = model.selectedController?.webView { model.hostWindow?.makeFirstResponder(webView) }
    }

    /// The mini player's Spotify button: opens Spotify's web player in the panel (at `song` when it isn't loaded
    /// yet, so a playing web player is never reloaded), or closes it when it's the one showing.
    func toggleSpotify(at song: URL?) {
        let spotify = SideApps.spotify(in: apps)
        if shownID == spotify.id {
            hide()
            return
        }
        if apps.first(where: { $0.id == spotify.id }) == nil { extraApp = spotify }
        if controllers[spotify.id] == nil { _ = load(spotify, at: song) }
        show(spotify)
    }

    func reload(_ id: UUID) { controllers[id]?.webView?.reload() }

    func goBack(_ id: UUID) { controllers[id]?.webView?.goBack() }

    func canGoBack(_ id: UUID) -> Bool { pages[id]?.canGoBack ?? false }

    /// Frees the app's page. It loads again on the next click.
    func unload(_ id: UUID) {
        if shownID == id { withMotion(model.motion) { shownID = nil } }
        if extraApp?.id == id { extraApp = nil }
        if let webView = controllers[id]?.webView { model.miniPlayer?.forget(webView) }
        controllers.removeValue(forKey: id)?.tearDown()
        pages[id] = nil
        phoneLayout[id] = nil
        recent.removeAll { $0 == id }
    }

    /// Moves the app's page into a real tab (nothing reloads). The app loads afresh next time.
    func openAsTab(_ id: UUID) {
        guard let controller = controllers.removeValue(forKey: id) else {
            if let app = app(id) { model.openNewTab(url: app.url) }
            return
        }
        if shownID == id { withMotion(model.motion) { shownID = nil } }
        if extraApp?.id == id { extraApp = nil }
        pages[id] = nil
        phoneLayout[id] = nil
        recent.removeAll { $0 == id }
        controller.webView?.pageZoom = 1 // Spotify was zoomed out to fit the panel; a tab has room
        model.adoptAsTab(controller)
    }

    /// Settings changed: forgets removed apps and reloads ones whose phone layout was switched.
    func appsDidChange() {
        // Spotify docked while its built-in panel was open: the same page, now in the bar.
        if let extra = extraApp, apps.contains(where: { $0.id == extra.id }) { extraApp = nil }
        let current = Dictionary(uniqueKeysWithValues: (apps + [extraApp].compactMap { $0 }).map { ($0.id, $0) })
        for id in Array(controllers.keys) {
            guard let app = current[id] else {
                unload(id)
                continue
            }
            if phoneLayout[id] != app.usesPhoneLayout, let webView = controllers[id]?.webView {
                phoneLayout[id] = app.usesPhoneLayout
                webView.customUserAgent = app.usesPhoneLayout ? SideApps.phoneUserAgent : nil
                fitToPanel(id)
                webView.load(URLRequest(url: app.url))
            }
        }
        trim()
    }

    /// The side apps feature was turned off: docked apps unload; Spotify opened from the mini player stays.
    func closeDocked() {
        for id in Array(controllers.keys) where id != extraApp?.id { unload(id) }
    }

    func tearDown() {
        for controller in controllers.values {
            if let webView = controller.webView { model.miniPlayer?.forget(webView) }
            controller.tearDown()
        }
        controllers.removeAll()
        pages.removeAll()
        recent.removeAll()
        extraApp = nil
        shownID = nil
    }

    // MARK: Private

    private func load(_ app: SideApp, at url: URL? = nil) -> TabWebController {
        let tab = BrowserTab(url: url ?? app.url, title: app.name)
        tab.favicon = FaviconLoader.shared.cached(host: app.url.host())
        // The Space's profile at first load, so the app shares that Space's sign-ins.
        let controller = TabWebController(tab: tab, profile: model.profile)
        controller.delegate = self
        controllers[app.id] = controller
        pages[app.id] = tab
        phoneLayout[app.id] = app.usesPhoneLayout
        return controller
    }

    private func trim() {
        // Music keeps playing after its panel closes, so it never counts against the budget.
        let budgeted = recent.filter { id in app(id).map(SideApps.keepsPlaying) != true }
        for id in SideApps.appsToUnload(recent: budgeted, showing: shownID, keep: settings.keepLoaded) {
            unload(id)
        }
    }

    private func appID(for controller: TabWebController) -> UUID? {
        controllers.first { $0.value === controller }?.key
    }
}

extension SideAppsHost: TabWebControllerDelegate {
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {
        model.openNewTab(url: url, select: !inBackground)
    }

    /// Sign-in windows and target=_blank links become tabs, like any page's pop-ups.
    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView? {
        model.tabController(controller, createPopupWith: configuration, inBackground: inBackground)
    }

    func tabControllerDidRequestClose(_ controller: TabWebController) {
        if let id = appID(for: controller) { unload(id) }
    }

    func tabControllerStateDidChange(_ controller: TabWebController) {}

    /// Side apps stay out of History: they're open all day and would bury real visits.
    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {}

    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {}

    func tabController(_ controller: TabWebController, didCreate webView: WKWebView) {
        guard let id = appID(for: controller), let app = app(id) else { return }
        // Set before the first load (`ensureWebView` loads right after this).
        if app.usesPhoneLayout { webView.customUserAgent = SideApps.phoneUserAgent }
    }
}
