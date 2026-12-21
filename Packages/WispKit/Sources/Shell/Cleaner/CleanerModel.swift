import AppKit
import BrowserCore
import DesignSystem
import Observation
import WebEngine
import WebKit

/// Clean up's state: how much there is of each item, your picks (kept in settings), and cleaning itself.
///
/// Why one shared model: measuring walks every data store, so it happens when the page opens and after a clean,
/// never in the background. Made the first time the page opens (`AppController`), so it costs nothing until then.
@MainActor
@Observable
final class CleanerModel {
    /// What a clean freed, shown at the top until you measure again or change a pick.
    struct Outcome: Equatable {
        let freed: Int64?
        let items: Set<CleanupItem>
        /// History was filled back in with wholesome pages.
        var soul = false
    }

    private(set) var estimate = CleanupEstimate()
    private(set) var isMeasuring = false
    private(set) var isCleaning = false
    private(set) var outcome: Outcome?
    /// Whether sizes have been measured at least once (the page shows a spinner until then).
    private(set) var hasMeasured = false
    @ObservationIgnored private var measureGeneration = 0

    @ObservationIgnored private let settingsStore: SettingsStore
    @ObservationIgnored private let library: Library
    /// Every website data store Wisp keeps on disk: the shared one and each Space's own.
    @ObservationIgnored private let stores: () -> [WKWebsiteDataStore]
    /// Favorites' addresses, for keeping their sites signed in.
    @ObservationIgnored private let favorites: () -> [URL]

    init(settings: SettingsStore, library: Library, stores: @escaping () -> [WKWebsiteDataStore],
         favorites: @escaping () -> [URL]) {
        settingsStore = settings
        self.library = library
        self.stores = stores
        self.favorites = favorites
    }

    // MARK: Picks

    var picks: CleanupSettings { settingsStore.settings.cleanup }

    func isPicked(_ item: CleanupItem) -> Bool { picks.items.contains(item) }

    func toggle(_ item: CleanupItem) {
        outcome = nil
        settingsStore.update { settings in
            if settings.cleanup.items.contains(item) { settings.cleanup.items.remove(item) }
            else { settings.cleanup.items.insert(item) }
        }
    }

    func setRange(_ range: CleanupRange) {
        outcome = nil
        settingsStore.update { $0.cleanup.range = range }
        Task { await measureCounts() }
    }

    func setKeepsFavorites(_ keeps: Bool) {
        settingsStore.update { $0.cleanup.keepsFavorites = keeps }
    }

    func setCleansSoul(_ cleans: Bool) {
        outcome = nil
        settingsStore.update { $0.cleanup.cleansSoul = cleans }
    }

    var favoriteCount: Int { keepList(always: true).sites.count }

    /// Whether the keep-favorites switch matters for the current picks.
    var keepingApplies: Bool { picks.items.contains { $0.signsOut } }

    private func keepList(always: Bool = false) -> CleanupKeepList {
        guard always || picks.keepsFavorites else { return .none }
        return CleanupKeepList(urls: favorites())
    }

    // MARK: Words

    var summary: CleanupSummary {
        if let outcome { return .cleaned(freed: outcome.freed, items: outcome.items, soul: outcome.soul) }
        return .ready(estimate, items: picks.items, range: picks.range)
    }

    /// Right after a clean it says so, rather than offering the few KB open tabs have saved again since.
    var buttonTitle: String {
        if outcome != nil { return "All clean" }
        return CleanupSummary.buttonTitle(estimate, items: picks.items, range: picks.range)
    }

    /// Off right after a clean, until you change a pick or open the page again.
    var canClean: Bool {
        outcome == nil && !isCleaning && hasMeasured && !picks.items.isEmpty && estimate.hasSomething(in: picks.items)
    }

    // MARK: Measuring and cleaning

    /// The page opened: forget the last clean's result and measure again.
    func pageOpened() async {
        outcome = nil
        await measure()
    }

    /// Measures everything again. Cheap enough to run each time the page opens. A later measure wins over one
    /// still running.
    func measure() async {
        measureGeneration += 1
        let generation = measureGeneration
        isMeasuring = true
        var amounts = await WebsiteDataCleaner.measure(stores())
        amounts.merge(await localAmounts()) { $1 }
        guard generation == measureGeneration else { return }
        estimate = CleanupEstimate(amounts: amounts)
        hasMeasured = true
        isMeasuring = false
    }

    /// History and downloads depend on the range; WebKit's data doesn't say when it was made, so it's left as is.
    private func measureCounts() async {
        guard hasMeasured else { return }
        estimate.amounts.merge(await localAmounts()) { $1 }
    }

    private func localAmounts() async -> [CleanupItem: CleanupEstimate.Amount] {
        let since = picks.range.since()
        return [
            .history: .init(count: await library.historyCount(since: since)),
            .downloads: .init(count: DownloadManager.shared.inactiveCount(since: since)),
        ]
    }

    /// Asks first when the picks sign you out of sites, then cleans and measures again to say what was freed.
    func clean(in window: NSWindow?) async {
        guard canClean else { return }
        let items = picks.items
        if items.contains(where: \.signsOut) {
            let keeping = picks.keepsFavorites && favoriteCount > 0
            let message = keeping
                ? "You'll be signed out of most sites. Your favorites stay signed in."
                : "You'll be signed out of most sites."
            let alert = WispAlert("Sign out of sites?", message: message,
                                  actions: [.init("Cancel", role: .cancel), .init("Clean", role: .destructive)])
            guard await WispAlertCenter.run(alert, in: window).action == 1 else { return }
        }
        isCleaning = true
        defer { isCleaning = false }
        let before = estimate.bytes(of: items)
        let since = picks.range.since()
        await WebsiteDataCleaner.clear(items, since: since, keeping: keepList(), in: stores())
        let soul = items.contains(.history) && picks.cleansSoul
        if soul {
            await library.clearHistoryCleaningSoul(since: since)
        } else if items.contains(.history) {
            await library.clearHistory(since: since)
        }
        if items.contains(.downloads) { DownloadManager.shared.clearInactive(since: since) }
        await measure()
        let after = estimate.bytes(of: items)
        let freed = before.map { max(0, $0 - (after ?? 0)) }
        outcome = Outcome(freed: freed, items: items, soul: soul)
    }
}
