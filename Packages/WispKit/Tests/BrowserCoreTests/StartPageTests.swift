import Foundation
import Testing
@testable import BrowserCore

@Suite("Start page")
struct StartPageTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func site(_ host: String, _ url: String, _ title: String = "", score: Int, daysAgo: Double = 0) -> VisitedSite {
        VisitedSite(host: host, topURL: URL(string: url)!, topTitle: title, score: score,
                    lastVisit: now.addingTimeInterval(-daysAgo * 86_400))
    }

    @Test func favoritesComeFirstAndHistoryFillsTheRest() {
        let favorites = [(id: Int64(7), url: URL(string: "https://www.github.com/me")!, title: "GitHub")]
        let visited = [site("github.com", "https://github.com/x", score: 99),
                       site("news.ycombinator.com", "https://news.ycombinator.com/item?id=1", "Hacker News", score: 40),
                       site("example.com", "https://example.com/a/b", score: 10)]
        let tiles = StartPageSites.tiles(favorites: favorites, visited: visited, limit: 8, now: now)
        #expect(tiles.map(\.host) == ["github.com", "news.ycombinator.com", "example.com"])
        #expect(tiles[0].source == .favorite(id: 7))
        #expect(tiles[0].url.absoluteString == "https://www.github.com/me")
        // History tiles open the site, not the page that happened to be visited most.
        #expect(tiles[2].url.absoluteString == "https://example.com/")
        #expect(tiles[2].name == "Example")
    }

    @Test func recentSitesOutrankOnesYouStoppedUsing() {
        let visited = [site("old.com", "https://old.com/", score: 100, daysAgo: 60),
                       site("new.com", "https://new.com/", score: 30, daysAgo: 0)]
        let tiles = StartPageSites.tiles(favorites: [], visited: visited, limit: 8, now: now)
        #expect(tiles.map(\.host) == ["new.com", "old.com"])
    }

    @Test func respectsTheLimitAndSkipsLocalPages() {
        let visited = (0..<12).map { site("s\($0).com", "https://s\($0).com/", score: 100 - $0) }
            + [site("localhost", "http://localhost:3000/", score: 1000)]
        let tiles = StartPageSites.tiles(favorites: [], visited: visited, limit: 8, now: now)
        #expect(tiles.count == 8)
        #expect(!tiles.contains { $0.host == "localhost" })
    }

    @Test func oneTilePerSiteName() {
        let visited = [site("en.wikipedia.org", "https://en.wikipedia.org/wiki/A", "A - Wikipedia", score: 50),
                       site("fr.wikipedia.org", "https://fr.wikipedia.org/wiki/B", "B — Wikipédia", score: 20),
                       site("de.wikipedia.org", "https://de.wikipedia.org/wiki/C", "C – Wikipedia", score: 10)]
        let tiles = StartPageSites.tiles(favorites: [], visited: visited, limit: 8, now: now)
        #expect(tiles.map(\.host) == ["en.wikipedia.org"])
    }

    @Test func namesComeFromTitlesOrTheHost() {
        #expect(StartPageSites.shortName(title: "GitHub · Build and ship software", host: "github.com") == "GitHub")
        #expect(StartPageSites.shortName(title: "Funny cats - YouTube", host: "youtube.com") == "YouTube")
        #expect(StartPageSites.shortName(title: "", host: "mail.google.com") == "Google")
        #expect(StartPageSites.shortName(title: "", host: "bbc.co.uk") == "Bbc")
        #expect(StartPageSites.shortName(title: "A very long page title that goes on and on", host: "nytimes.com") == "Nytimes")
    }

    @Test func cleansHistoryLabelsAndKeepsSavedFavoriteNames() throws {
        let favorites = [(id: Int64(1), url: try #require(URL(string: "https://example.org")), title: "Draft (2)")]
        let visited = [site("chat.test", "https://chat.test/", "(12) Chat", score: 3),
                       site("mail.test", "https://mail.test/", "Inbox (1,230)", score: 2),
                       site("work.test", "https://work.test/", "Working…", score: 1)]
        let tiles = StartPageSites.tiles(favorites: favorites, visited: visited, limit: 8, now: now)
        #expect(tiles.map(\.name) == ["Draft (2)", "Chat", "Inbox", "Work"])
    }

    @Test func greetingFollowsTheClock() {
        #expect(StartGreeting.text(hour: 8) == "Good morning")
        #expect(StartGreeting.text(hour: 13) == "Good afternoon")
        #expect(StartGreeting.text(hour: 19) == "Good evening")
        #expect(StartGreeting.text(hour: 2) == "Hello, night owl")
    }

    @Test func topSitesGroupsPagesBySite() async throws {
        let db = try LibraryDatabase(url: nil)
        for _ in 0..<3 {
            try await db.recordVisit(url: URL(string: "https://github.com/apple/swift")!, title: "apple/swift", typed: false, at: now)
        }
        try await db.recordVisit(url: URL(string: "https://www.github.com/")!, title: "GitHub", typed: true, at: now)
        try await db.recordVisit(url: URL(string: "https://example.com/")!, title: "Example", typed: false, at: now)
        try await db.recordVisit(url: URL(string: "https://ancient.com/")!, title: "Old", typed: false,
                                 at: now.addingTimeInterval(-200 * 86_400))
        let sites = try await db.topSites(limit: 10, now: now)
        #expect(sites.map(\.host) == ["github.com", "example.com"])
        #expect(sites.first?.topURL.absoluteString == "https://github.com/apple/swift")
    }
}
