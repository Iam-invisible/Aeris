import Foundation
import SQLite3
import Testing
@testable import BrowserCore

@Suite("History & bookmarks")
struct LibraryTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func entry(_ url: String, title: String = "", visits: Int = 1, typed: Int = 0, daysAgo: Double = 0) -> HistoryEntry {
        HistoryEntry(id: 0, url: URL(string: url)!, title: title, visitCount: visits, typedCount: typed,
                     lastVisit: now.addingTimeInterval(-daysAgo * 86_400))
    }

    @Test func recordsAndSearchesByPrefix() async throws {
        let db = try LibraryDatabase(url: nil)
        try await db.recordVisit(url: URL(string: "https://github.com/apple/swift")!, title: "apple/swift", typed: false, at: now)
        try await db.recordVisit(url: URL(string: "https://www.wikipedia.org/")!, title: "Wikipedia", typed: true, at: now)
        let hits = try await db.searchHistory("gith", now: now)
        #expect(hits.map { $0.url.host() } == ["github.com"])
        let byTitle = try await db.searchHistory("wiki", now: now)
        #expect(byTitle.first?.title == "Wikipedia")
        let none = try await db.searchHistory("nothing-here", now: now)
        #expect(none.isEmpty)
    }

    @Test func repeatVisitsBumpCountsAndKeepTitle() async throws {
        let db = try LibraryDatabase(url: nil)
        let url = URL(string: "https://example.com/")!
        try await db.recordVisit(url: url, title: "Example", typed: true, at: now)
        try await db.recordVisit(url: url, title: "", typed: false, at: now)
        let found = try await db.searchHistory("example", now: now)
        let hit = try #require(found.first)
        #expect(hit.visitCount == 2)
        #expect(hit.typedCount == 1)
        #expect(hit.title == "Example")
        try await db.updateTitle(url: url, title: "Example Domain")
        let renamed = try await db.searchHistory("domain", now: now)
        #expect(renamed.count == 1)
    }

    @Test func clearHistorySince() async throws {
        let db = try LibraryDatabase(url: nil)
        try await db.recordVisit(url: URL(string: "https://old.com")!, title: "", typed: false, at: now.addingTimeInterval(-7200))
        try await db.recordVisit(url: URL(string: "https://new.com")!, title: "", typed: false, at: now)
        try await db.clearHistory(since: now.addingTimeInterval(-3600))
        let remaining = try await db.recentHistory(limit: 10)
        #expect(remaining.map { $0.url.host() } == ["old.com"])
        try await db.clearHistory(since: nil)
        let count = try await db.historyCount()
        #expect(count == 0)
    }

    @Test func rankerPrefersTypedFrequentDomainMatches() {
        let deep = entry("https://news.example.com/github-story", title: "Why github is great", visits: 1, daysAgo: 1)
        let home = entry("https://github.com/", title: "GitHub", visits: 5, typed: 2, daysAgo: 1)
        let old = entry("https://github.com/old", title: "Old repo", visits: 5, daysAgo: 200)
        let ranked = HistoryRanker.rank([deep, old, home], query: "git", now: now, limit: 3)
        #expect(ranked.first?.url.absoluteString == "https://github.com/")
    }

    @Test func inlineAutocomplete() {
        let candidates = [entry("https://www.github.com/apple/swift"), entry("https://gitlab.com/")]
        #expect(InlineAutocomplete.completion(for: "git", candidates: candidates) == "hub.com")
        #expect(InlineAutocomplete.completion(for: "www.git", candidates: candidates) == "hub.com")
        #expect(InlineAutocomplete.completion(for: "github.com/ap", candidates: candidates) == "ple/swift")
        #expect(InlineAutocomplete.completion(for: "github.com", candidates: candidates) == nil)
        #expect(InlineAutocomplete.completion(for: "git hub", candidates: candidates) == nil)
    }

    @Test func bookmarksUpsertAndDelete() async throws {
        let db = try LibraryDatabase(url: nil)
        let a = try await db.upsertBookmark(url: URL(string: "https://a.com")!, title: "A", isFavorite: false)
        let b = try await db.upsertBookmark(url: URL(string: "https://b.com")!, title: "B", isFavorite: true)
        #expect(b.position > a.position)
        _ = try await db.upsertBookmark(url: URL(string: "https://a.com")!, title: "A2", isFavorite: true)
        let all = try await db.allBookmarks()
        #expect(all.map(\.title) == ["A2", "B"])
        let allFavorites = all.allSatisfy(\.isFavorite)
        #expect(allFavorites)
        try await db.deleteBookmark(id: a.id)
        let afterDelete = try await db.allBookmarks()
        #expect(afterDelete.map(\.title) == ["B"])
    }

    @Test func importedBookmarksKeepFoldersAndSkipDuplicates() async throws {
        let db = try LibraryDatabase(url: nil)
        _ = try await db.upsertBookmark(url: URL(string: "https://a.com")!, title: "Mine", isFavorite: false)
        let added = try await db.importBookmarks([
            (url: URL(string: "https://a.com")!, title: "Theirs", folder: ["X"], isFavorite: true),
            (url: URL(string: "https://b.com")!, title: "B", folder: ["Work", "Docs"], isFavorite: false),
            (url: URL(string: "https://c.com")!, title: "C", folder: [], isFavorite: true),
        ])
        #expect(added == 2)
        let all = try await db.allBookmarks()
        #expect(all.map(\.title) == ["Mine", "B", "C"])
        #expect(all.map(\.folder) == [[], ["Work", "Docs"], []])
        #expect(all.map(\.isFavorite) == [false, false, true])
    }

    /// A library from before folders existed opens, and its bookmarks have no folder.
    @Test func opensVersion1Libraries() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lib-v1-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        var handle: OpaquePointer?
        #expect(sqlite3_open(url.path, &handle) == SQLITE_OK)
        let v1 = """
        CREATE TABLE pages(id INTEGER PRIMARY KEY, url TEXT NOT NULL UNIQUE, host TEXT NOT NULL, title TEXT NOT NULL DEFAULT '',
            visit_count INTEGER NOT NULL DEFAULT 0, typed_count INTEGER NOT NULL DEFAULT 0, last_visit REAL NOT NULL);
        CREATE TABLE bookmarks(id INTEGER PRIMARY KEY, url TEXT NOT NULL UNIQUE, title TEXT NOT NULL DEFAULT '',
            is_favorite INTEGER NOT NULL DEFAULT 0, position REAL NOT NULL, created REAL NOT NULL);
        INSERT INTO bookmarks(url, title, is_favorite, position, created) VALUES ('https://old.com', 'Old', 1, 1, 0);
        PRAGMA user_version = 1;
        """
        #expect(sqlite3_exec(handle, v1, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)
        let db = try LibraryDatabase(url: url)
        let all = try await db.allBookmarks()
        #expect(all.map(\.title) == ["Old"])
        #expect(all.first?.folder == [])
    }

    /// Budget from PERFORMANCE.md: command-bar history results in < 30 ms over 100k pages.
    @Test func searchIsFastWith100kPages() async throws {
        let db = try LibraryDatabase(url: nil)
        let words = ["swift", "apple", "news", "recipe", "travel", "github", "docs", "music", "video", "shop"]
        var entries: [(url: URL, title: String, visits: Int, typed: Int, lastVisit: Date)] = []
        entries.reserveCapacity(100_000)
        for i in 0..<100_000 {
            let word = words[i % 10]
            let url = URL(string: "https://site\(i % 5000).com/\(word)/\(i)")!
            let title = "\(word.capitalized) page \(i) \(words[(i / 10) % 10])"
            let typed = i % 13 == 0 ? 1 : 0
            entries.append((url: url, title: title, visits: i % 7 + 1, typed: typed,
                            lastVisit: now.addingTimeInterval(-Double(i) * 60)))
        }
        try await db.importVisits(entries)
        let clock = ContinuousClock()
        var worst = Duration.zero
        for query in ["s", "sw", "swi", "site12", "recipe trav", "gith"] {
            let elapsed = try await clock.measure { _ = try await db.searchHistory(query, now: now) }
            print("  history search \"\(query)\": \(elapsed)")
            worst = max(worst, elapsed)
        }
        print("Worst history search over 100k pages: \(worst)")
        #expect(worst < .milliseconds(30))
    }
}

@Suite("Command bar sources")
struct CommandSourcesTests {
    let window = UUID()

    @Test func historyHitAlreadyOpenBecomesSwitchToTab() {
        let open = OpenTabInfo(windowID: window, tabID: UUID(), title: "Swift", url: URL(string: "https://swift.org/"))
        let history = [HistoryEntry(id: 1, url: URL(string: "https://swift.org")!, title: "Swift", visitCount: 3,
                                    typedCount: 0, lastVisit: .now),
                       HistoryEntry(id: 2, url: URL(string: "https://swift.org/blog")!, title: "Swift Blog", visitCount: 1,
                                    typedCount: 0, lastVisit: .now)]
        let rows = CommandSuggestionBuilder.suggestions(
            for: "swift", sources: .init(openTabs: [open], history: history), engine: .google)
        #expect(rows[0] == .search(query: "swift", engine: .google))
        #expect(rows[1] == .switchToTab(open))
        #expect(rows[2] == .page(url: URL(string: "https://swift.org/blog")!, title: "Swift Blog", source: .history))
        #expect(rows.count == 3)
    }

    @Test func engineSuggestionsComeLastAndSkipTheQuery() {
        let rows = CommandSuggestionBuilder.suggestions(
            for: "cats", sources: .init(openTabs: [], searchSuggestions: ["cats", "cats memes", "cats facts"]),
            engine: .duckDuckGo)
        #expect(rows == [.search(query: "cats", engine: .duckDuckGo),
                         .searchSuggestion(query: "cats memes", engine: .duckDuckGo),
                         .searchSuggestion(query: "cats facts", engine: .duckDuckGo)])
    }

    @Test func parsesOpenSearchJSON() {
        let data = #"["cat",["cat videos","catalog"],[],[]]"#.data(using: .utf8)!
        #expect(SearchSuggestionService.parse(data) == ["cat videos", "catalog"])
        #expect(SearchSuggestionService.parse(Data("nope".utf8)).isEmpty)
    }
}
