import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Forgets the sites you marked "Forget this site when I close it" once no tab is on them: their cookies, site data
/// and cache in every profile, their pages in History and Rewind, and their entries in Reopen Closed Tab.
///
/// It acts only when something closes (a tab, a window), never when a tab merely moves to another page: signing in
/// through another site (shop → accounts.google.com → shop) mustn't wipe the shop's cookies halfway. A tab that left
/// the site is caught at the next close. Sites still pending at quit are forgotten at the next launch.
@MainActor
final class SiteForgetter {
    static let shared = SiteForgetter()

    struct Hooks {
        var settings: SettingsStore
        var library: Library
        /// Every profile's website data store that's kept on disk (private windows keep nothing).
        var stores: () -> [WKWebsiteDataStore]
        /// Every page open in a regular window, side app or mini window, sleeping tabs included.
        var openURLs: () -> [URL]
        /// Drops closed tabs on these sites from every window's Reopen Closed Tab list.
        var forgetClosedTabs: (Set<String>) -> Void
    }

    private var hooks: Hooks?
    /// Sites on the list visited since they were last forgotten.
    private var pending: Set<String> = []
    private var check: Task<Void, Never>?

    /// Starts with every site on the list pending, so anything left from the last run (a quit, a crash) goes once the
    /// restored windows are open.
    func start(_ hooks: Hooks) {
        self.hooks = hooks
        pending = hooks.settings.settings.forgetOnCloseSites
        if !pending.isEmpty { scheduleCheck(after: .seconds(5)) }
    }

    /// A page committed in a tab. Private windows don't count: they keep nothing on disk.
    func pageOpened(_ url: URL?, isPrivate: Bool) {
        guard !isPrivate, let hooks, let site = ForgetOnClose.site(for: url),
              hooks.settings.settings.forgetOnCloseSites.contains(site) else { return }
        pending.insert(site)
    }

    /// Forgetting was just turned on for `site` (from the shield, so a page on it is open): it was visited, even though
    /// its page loaded before the site was on the list.
    func siteAdded(_ site: String) {
        pending.insert(site)
    }

    /// A tab or a window closed. Waits a moment, so closing several tabs forgets once.
    func somethingClosed() {
        guard !pending.isEmpty else { return }
        scheduleCheck(after: .seconds(1))
    }

    private func scheduleCheck(after delay: Duration) {
        check?.cancel()
        check = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.forgetDueSites()
        }
    }

    /// Forgets the pending sites no page is on now, and returns them.
    @discardableResult
    func forgetDueSites() async -> Set<String> {
        guard let hooks else { return [] }
        let due = ForgetOnClose.due(pending, list: hooks.settings.settings.forgetOnCloseSites, open: hooks.openURLs())
        // Sites taken off the list meanwhile are dropped too.
        pending = pending.intersection(hooks.settings.settings.forgetOnCloseSites).subtracting(due)
        guard !due.isEmpty else { return [] }
        hooks.forgetClosedTabs(due)
        await WebsiteDataCleaner.forget(sites: due, in: hooks.stores())
        await hooks.library.cleanSoul(sites: due.sorted(), swap: false)
        return due
    }
}
