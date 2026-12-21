import AppKit
import BrowserCore
import Observation
import WebEngine

/// App-wide history and bookmarks, shared by every window.
/// The database itself is an actor, so all reads and writes happen off the main thread.
/// Bookmarks are few, so they're also kept in memory for instant favorites/command-bar matching.
@MainActor
@Observable
final class Library {
    let database: LibraryDatabase?
    /// Made on first use: suggestions are off by default, and the service owns a URL session.
    @ObservationIgnored private(set) lazy var suggestionService = SearchSuggestionService()
    private(set) var bookmarks: [Bookmark] = []
    /// The latest pages, kept ready for the History menu (menus must be filled synchronously).
    private(set) var recentPages: [HistoryEntry] = []
    /// Bumped whenever history changes, so open history views know to reload.
    @ObservationIgnored var onHistoryClear: (() -> Void)?
    private(set) var historyRevision = 0
    @ObservationIgnored private var recentRefresh: Task<Void, Never>?

    var favorites: [Bookmark] { bookmarks.filter(\.isFavorite) }
    var regularBookmarks: [Bookmark] { bookmarks.filter { !$0.isFavorite } }

    init() {
        let url = Brand.applicationSupportURL.appendingPathComponent("Library.sqlite")
        database = try? LibraryDatabase(url: url)
        Task {
            await reloadBookmarks()
            await refreshRecent()
        }
    }

    // MARK: History

    /// Only real web pages are recorded; never anything from a private window (callers check that).
    func recordVisit(url: URL, title: String, typed: Bool) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
        let database = database
        Task.detached(priority: .utility) {
            try? await database?.recordVisit(url: url, title: title, typed: typed)
        }
        scheduleRecentRefresh()
    }

    private func scheduleRecentRefresh() {
        recentRefresh?.cancel()
        recentRefresh = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.refreshRecent()
        }
    }

    func refreshRecent() async {
        recentPages = (try? await database?.recentHistory(limit: 15)) ?? []
        historyRevision += 1
    }

    func updateTitle(url: URL, title: String) {
        let database = database
        Task.detached(priority: .utility) {
            try? await database?.updateTitle(url: url, title: title)
        }
        scheduleRecentRefresh()
    }

    func searchHistory(_ text: String, limit: Int = 8) async -> [HistoryEntry] {
        (try? await database?.searchHistory(text, limit: limit)) ?? []
    }

    func recentHistory(limit: Int) async -> [HistoryEntry] {
        (try? await database?.recentHistory(limit: limit)) ?? []
    }

    /// The sites visited most lately, one per site (the start page's tiles).
    func topSites(limit: Int) async -> [VisitedSite] {
        (try? await database?.topSites(limit: limit)) ?? []
    }

    func searchHistoryList(_ text: String) async -> [HistoryEntry] {
        (try? await database?.searchHistory(text, limit: 500)) ?? []
    }

    func deleteHistory(ids: [Int64]) async {
        let addresses = (try? await database?.addresses(ids: ids)) ?? []
        KnownIdeas.shared.forgetExplained(at: addresses)
        Rewind.shared.forget(addresses: addresses)
        try? await database?.deleteHistory(ids: ids)
        await refreshRecent()
    }

    /// Pages in history visited at or after `since` (all of them when nil).
    func historyCount(since: Date?) async -> Int {
        (try? await database?.historyCount(since: since)) ?? 0
    }

    func clearHistory(since: Date?) async {
        onHistoryClear?()
        try? await database?.clearHistory(since: since)
        KnownIdeas.shared.forgetExplained(since: since)
        Rewind.shared.forget(since: since)
        await refreshRecent()
    }

    /// Clears history like `clearHistory(since:)`, then fills it back in with wholesome pages at the times that
    /// were cleared ("Clean your soul" in Clean up).
    func clearHistoryCleaningSoul(since: Date?) async {
        onHistoryClear?()
        let times = (try? await database?.historyVisitTimes(since: since)) ?? []
        try? await database?.clearHistory(since: since)
        KnownIdeas.shared.forgetExplained(since: since)
        Rewind.shared.forget(since: since)
        try? await database?.addWholesomeVisits(WholesomeHistory.replacements(for: times))
        await refreshRecent()
    }

    /// History's busiest hosts, for picking sites in History's "Clean your soul".
    func busiestHosts(limit: Int) async -> [(host: String, visits: Int)] {
        (try? await database?.busiestHosts(limit: limit)) ?? []
    }

    /// How many visits history has on each of `sites`.
    func visitCounts(onSites sites: [String]) async -> [String: Int] {
        var counts: [String: Int] = [:]
        for site in sites {
            counts[site] = ((try? await database?.pages(onSite: site)) ?? []).reduce(0) { $0 + $1.visits }
        }
        return counts
    }

    /// History's "Clean your soul": removes every page on `sites` and, if `swap`, puts a wholesome page at each of
    /// their times. Returns how many pages were removed.
    @discardableResult
    func cleanSoul(sites: [String], swap: Bool) async -> Int {
        guard let database else { return 0 }
        var ids: [Int64] = []
        var times: [Date] = []
        for site in sites {
            for page in (try? await database.pages(onSite: site)) ?? [] {
                ids.append(page.id)
                times.append(page.lastVisit)
            }
        }
        try? await database.deleteHistory(ids: ids)
        KnownIdeas.shared.forgetExplained(onSites: sites)
        Rewind.shared.forget(sites: sites)
        if swap { try? await database.addWholesomeVisits(WholesomeHistory.replacements(for: times)) }
        await refreshRecent()
        return ids.count
    }

    // MARK: Bookmarks

    func reloadBookmarks() async {
        bookmarks = (try? await database?.allBookmarks()) ?? []
    }

    func bookmark(for url: URL?) -> Bookmark? {
        guard let url else { return nil }
        let key = URLInputResolver.normalizedKey(url)
        return bookmarks.first { URLInputResolver.normalizedKey($0.url) == key }
    }

    func addBookmark(url: URL, title: String, favorite: Bool) async {
        _ = try? await database?.upsertBookmark(url: url, title: title, isFavorite: favorite)
        await reloadBookmarks()
    }

    func removeBookmark(_ bookmark: Bookmark) async {
        try? await database?.deleteBookmark(id: bookmark.id)
        await reloadBookmarks()
    }

    func setFavorite(_ bookmark: Bookmark, _ favorite: Bool) async {
        _ = try? await database?.upsertBookmark(url: bookmark.url, title: bookmark.title, isFavorite: favorite)
        await reloadBookmarks()
    }

    /// Moves a favorite to just before `target`, or to the end when `target` is nil (favorites-grid drag).
    /// The new order is applied in memory first so the grid animates immediately; the write follows.
    func moveFavorite(id: Int64, before targetID: Int64?) {
        var ordered = favorites
        guard let from = ordered.firstIndex(where: { $0.id == id }), id != targetID else { return }
        let moving = ordered.remove(at: from)
        let to = targetID.flatMap { target in ordered.firstIndex { $0.id == target } } ?? ordered.count
        let before = to > 0 ? ordered[to - 1].position : nil
        let after = to < ordered.count ? ordered[to].position : nil
        let position = switch (before, after) {
        case let (b?, a?): (b + a) / 2
        case let (b?, nil): b + 1
        case let (nil, a?): a - 1
        case (nil, nil): moving.position
        }
        if let index = bookmarks.firstIndex(where: { $0.id == id }) {
            bookmarks[index].position = position
            bookmarks.sort { $0.position < $1.position }
        }
        Task {
            try? await database?.setBookmarkPosition(id: id, position: position)
        }
    }
}
