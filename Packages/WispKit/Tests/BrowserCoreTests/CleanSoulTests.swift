import Foundation
import Testing
@testable import BrowserCore

@Suite("Clean your soul and the panic button")
struct CleanSoulTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func wholesomeVisitsKeepTheTimes() {
        let times = (0..<5).map { now.addingTimeInterval(Double(-$0) * 600) }
        let swaps = WholesomeHistory.replacements(for: times.shuffled(), seed: 7)
        #expect(swaps.map(\.date) == times)
        #expect(Set(swaps.map(\.page)).count == 5)
        #expect(swaps.allSatisfy { WholesomeHistory.pages.contains($0.page) })
        #expect(WholesomeHistory.replacements(for: times, seed: 7).map(\.page) == swaps.map(\.page))
        #expect(WholesomeHistory.replacements(for: []).isEmpty)
    }

    @Test func wholesomeVisitsAreCappedAndSpreadOut() {
        let times = (0..<1000).map { now.addingTimeInterval(Double(-$0)) }
        let swaps = WholesomeHistory.replacements(for: times, seed: 1)
        #expect(swaps.count == WholesomeHistory.maximumVisits)
        #expect(swaps.first?.date == now)
        // Every page shows up before any repeats.
        let firstRound = swaps.prefix(WholesomeHistory.pages.count).map(\.page)
        #expect(Set(firstRound).count == WholesomeHistory.pages.count)
    }

    @Test func wholesomePagesAreRealAddresses() {
        #expect(WholesomeHistory.pages.count >= 30)
        #expect(Set(WholesomeHistory.pages.map(\.url)).count == WholesomeHistory.pages.count)
        #expect(WholesomeHistory.pages.allSatisfy { $0.url.scheme == "https" && !$0.title.isEmpty })
    }

    @Test func candidatesMergeBySiteAndRememberPicks() {
        let hosts: [(host: String, visits: Int)] = [("youtube.com", 50), ("m.youtube.com", 10), ("github.com", 40),
                                                    ("wikipedia.org", 5)]
        let list = SoulSites.candidates(hosts: hosts, remembered: ["youtube.com", "tiktok.com"], counts: ["tiktok.com": 3])
        #expect(list.map(\.site) == ["tiktok.com", "youtube.com", "github.com", "wikipedia.org"])
        #expect(list.first { $0.site == "youtube.com" }?.visits == 60)
        #expect(list.first { $0.site == "youtube.com" }?.isTimeSink == true)
        #expect(list.filter(\.isPicked).map(\.site) == ["tiktok.com", "youtube.com"])
        #expect(list.first { $0.site == "github.com" }?.isTimeSink == false)
        #expect(SoulSites.candidates(hosts: hosts, remembered: [], limit: 1).map(\.site) == ["youtube.com"])
        let local: [(host: String, visits: Int)] = [("127.0.0.1", 300), ("localhost", 200), ("app.test", 90),
                                                    ("::1", 80), ("reddit.com", 2)]
        #expect(SoulSites.candidates(hosts: local, remembered: []).map(\.site) == ["reddit.com"])
    }

    @Test func typedSitesBecomeSites() {
        #expect(SoulSites.site(fromTyped: "https://www.YouTube.com/watch?v=1") == "youtube.com")
        #expect(SoulSites.site(fromTyped: " reddit.com ") == "reddit.com")
        #expect(SoulSites.site(fromTyped: "news.bbc.co.uk") == "bbc.co.uk")
        #expect(SoulSites.site(fromTyped: "not a site") == nil)
        #expect(SoulSites.site(fromTyped: "localhost") == nil)
        #expect(SoulSites.site(fromTyped: "127.0.0.1:8080") == nil)
        #expect(SoulSites.site(fromTyped: "") == nil)
    }

    @Test func soulSwapKeepsTheRestOfHistory() async throws {
        let db = try LibraryDatabase(url: nil)
        try await db.recordVisit(url: URL(string: "https://www.youtube.com/watch?v=1")!, title: "", typed: false, at: now)
        try await db.recordVisit(url: URL(string: "https://m.youtube.com/shorts/2")!, title: "", typed: false,
                                 at: now.addingTimeInterval(-60))
        try await db.recordVisit(url: URL(string: "https://github.com/apple/swift")!, title: "", typed: false, at: now)
        let pages = try await db.pages(onSite: "youtube.com")
        #expect(pages.count == 2)
        try await db.deleteHistory(ids: pages.map(\.id))
        try await db.addWholesomeVisits(WholesomeHistory.replacements(for: pages.map(\.lastVisit), seed: 3))
        #expect(try await db.pages(onSite: "youtube.com").isEmpty)
        #expect(try await db.historyCount(since: nil) == 3)
        let recent = try await db.recentHistory(limit: 10)
        #expect(recent.contains { $0.url.host() == "github.com" })
        #expect(recent.filter { $0.url.host() != "github.com" }.allSatisfy { entry in
            WholesomeHistory.pages.contains { $0.url == entry.url }
        })
        #expect(try await db.busiestHosts(limit: 10).contains { $0.host == "github.com" })
    }

    @Test func visitTimesFollowTheRange() async throws {
        let db = try LibraryDatabase(url: nil)
        try await db.recordVisit(url: URL(string: "https://a.example/")!, title: "", typed: false, at: now.addingTimeInterval(-7200))
        try await db.recordVisit(url: URL(string: "https://b.example/")!, title: "", typed: false, at: now)
        #expect(try await db.historyVisitTimes(since: nil) == [now, now.addingTimeInterval(-7200)])
        #expect(try await db.historyVisitTimes(since: now.addingTimeInterval(-3600)) == [now])
    }

    @Test func soulSettingsSurvive() throws {
        var picks = CleanupSettings()
        #expect(!picks.cleansSoul && picks.soulSwapsInWholesome && picks.soulSites.isEmpty)
        picks.cleansSoul = true
        picks.soulSites = ["youtube.com"]
        picks.soulSwapsInWholesome = false
        #expect(try JSONDecoder().decode(CleanupSettings.self, from: JSONEncoder().encode(picks)) == picks)
        let old = #"{"items":["cache"],"range":"allTime","keepsFavorites":true}"#.data(using: .utf8)!
        #expect(try JSONDecoder().decode(CleanupSettings.self, from: old).cleansSoul == false)
    }

    @Test func soulCaption() {
        #expect(CleanupSummary.cleaned(freed: nil, items: [.history], soul: true).caption
            == "History cleared, and your soul too")
        #expect(CleanupSummary.cleaned(freed: nil, items: [.cache], soul: true).caption == "Cache cleared")
    }

    @Test func panicHasAKeyAndAPage() throws {
        #expect(ShortcutPreset.arc.shortcut(for: .panic) == KeyShortcut("p", [.control, .command]))
        for preset in ShortcutPreset.allCases {
            let map = ShortcutMap(preset: preset)
            let panic = map.shortcut(for: .panic)
            #expect(ShortcutAction.allCases.filter { map.shortcut(for: $0) == panic }.count == 1)
        }
        #expect(ShortcutMap.problem(with: KeyShortcut(.f12, [])) == nil)
        var settings = BrowserSettings()
        settings.panic.page = .googleDocs
        let round = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(round.panic.page == .googleDocs)
        #expect(PanicPage.allCases.allSatisfy { $0.url.scheme == "https" })
        #expect(WispTool.panic.category == .privacy)
    }
}
