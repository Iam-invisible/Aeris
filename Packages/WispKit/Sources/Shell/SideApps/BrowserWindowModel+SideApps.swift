import BrowserCore
import DesignSystem
import Foundation
import WebKit

/// Side apps in a window: the bar's apps, opening one beside the page, and adding the page you're on.
extension BrowserWindowModel {
    /// Side apps exist in regular windows while the feature is on. Private windows keep nothing, so they have none.
    var hasSideApps: Bool { isEnabled(.sideApps) && !isPrivate }

    /// Whether the thin bar of app icons shows at the window's edge.
    var showsSideAppsBar: Bool { hasSideApps && settings.settings.sideApps.showsBar }

    /// The VPN button sits at the bottom of the side apps bar while that bar shows, keeping the sidebar's bottom
    /// row and the tab bar for tabs and Spaces. Without the bar it goes back to the sidebar (or the tab bar).
    var vpnButtonInSideAppsBar: Bool { showsSideAppsBar }

    /// The window's side apps, made on first use.
    func sideAppsHost() -> SideAppsHost {
        if let sideApps { return sideApps }
        let host = SideAppsHost(model: self)
        sideApps = host
        return host
    }

    func toggleSideApp(_ app: SideApp) {
        guard hasSideApps else { return }
        sideAppsHost().toggle(app)
    }

    /// Docks a site and opens it.
    func addSideApp(_ app: SideApp) {
        guard hasSideApps else { return }
        var added: SideApp?
        settings.update { added = SideApps.add(app, to: &$0.sideApps.apps) }
        if let added { sideAppsHost().show(added) }
    }

    /// Docks the page you're on (its site's name from the title, like web apps).
    func addSelectedTabToSideApps() {
        guard hasSideApps else { return }
        guard let tab = selectedTab, let url = tab.url, let host = url.host() else {
            showPageToolNote("Open a site first, then add it to side apps.")
            return
        }
        if SideApps.app(for: url, in: settings.settings.sideApps.apps) != nil {
            showPageToolNote("\(WebAppNaming.suggestedName(title: tab.title, host: host)) is already in side apps.")
            return
        }
        let app = SideApp(url: url, name: WebAppNaming.suggestedName(title: tab.title, host: host))
        settings.update { SideApps.add(app, to: &$0.sideApps.apps) }
        if !settings.settings.sideApps.showsBar { settings.update { $0.sideApps.showsBar = true } }
        showPageToolNote("Added \(app.name) to side apps.")
    }

    func removeSideApp(_ id: UUID) {
        sideApps?.unload(id)
        settings.update { $0.sideApps.apps.removeAll { $0.id == id } }
    }

    func setSideAppPhoneLayout(_ id: UUID, _ on: Bool) {
        settings.update { settings in
            guard let index = settings.sideApps.apps.firstIndex(where: { $0.id == id }) else { return }
            settings.sideApps.apps[index].usesPhoneLayout = on
        }
        sideApps?.appsDidChange()
    }

    func moveSideApp(_ id: UUID, before target: UUID?) {
        withMotion(motion) { settings.update { SideApps.move(id, before: target, in: &$0.sideApps.apps) } }
    }

    /// View ▸ Show Side Apps Bar.
    func toggleSideAppsBar() {
        guard hasSideApps else { return }
        withMotion(motion) { settings.update { $0.sideApps.showsBar.toggle() } }
    }

    /// The feature was turned off: every docked app unloads. Spotify opened from the mini player stays.
    func closeSideApps() {
        sideApps?.closeDocked()
    }

    /// The mini player's Spotify button: Spotify's web player beside the page, at `song` if it isn't open yet.
    /// Works with side apps off too (it's the mini player's panel then); private windows keep nothing, so not there.
    @discardableResult
    func toggleSpotifyPanel(at song: URL?) -> Bool {
        guard !isPrivate else { return false }
        sideAppsHost().toggleSpotify(at: song)
        return true
    }

    /// Shows the side app with this page (the mini player's "show Spotify"), or closes it if it's showing.
    /// False when the page isn't one of this window's side apps.
    func revealSideApp(_ webView: WKWebView) -> Bool {
        guard let host = sideApps, let id = host.appID(of: webView), let app = host.app(id) else { return false }
        host.toggle(app)
        return true
    }

    /// Whether the panel may show this app: docked apps need the feature; Spotify from the mini player doesn't.
    func canShowSideApp(_ app: SideApp) -> Bool {
        hasSideApps || (!isPrivate && app.id == sideApps?.extraApp?.id)
    }
}
