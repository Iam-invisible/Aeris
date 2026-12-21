import Foundation
import Testing
@testable import BrowserCore

@Suite("Clean up")
struct CleanupTests {
    let mb: Int64 = 1_000_000

    func estimate(cache: Int64? = 210_000_000, siteData: Int64? = 80_000_000, cookies: Int = 40,
                  history: Int = 1200, downloads: Int = 3) -> CleanupEstimate {
        CleanupEstimate(amounts: [
            .cache: .init(bytes: cache, count: 30),
            .cookies: .init(bytes: cache == nil ? nil : 400_000, count: cookies),
            .siteData: .init(bytes: siteData, count: 12),
            .history: .init(count: history),
            .downloads: .init(count: downloads),
        ])
    }

    // MARK: Ranges

    @Test func rangesReachBack() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000 + 15 * 3600)
        #expect(CleanupRange.allTime.since(now: now, calendar: calendar) == nil)
        #expect(CleanupRange.lastHour.since(now: now, calendar: calendar) == now.addingTimeInterval(-3600))
        let midnight = calendar.startOfDay(for: now)
        #expect(CleanupRange.today.since(now: now, calendar: calendar) == midnight)
        #expect(CleanupRange.lastWeek.since(now: now, calendar: calendar) == midnight.addingTimeInterval(-7 * 86_400))
    }

    // MARK: Keeping favorites

    @Test func keepsWholeSitesOfFavorites() {
        let keep = CleanupKeepList(urls: [URL(string: "https://mail.example.com/inbox")!,
                                          URL(string: "https://www.bbc.co.uk/")!,
                                          URL(string: "wisp://settings")!])
        #expect(keep.sites == ["example.com", "bbc.co.uk"])
        #expect(keep.keeps(domain: ".example.com"))
        #expect(keep.keeps(domain: "accounts.example.com"))
        #expect(keep.keeps(domain: "example.com"))
        #expect(keep.keeps(domain: ".news.bbc.co.uk"))
        #expect(!keep.keeps(domain: "co.uk"))
        #expect(!keep.keeps(domain: "notexample.com"))
        #expect(!keep.keeps(domain: ""))
        #expect(!CleanupKeepList.none.keeps(domain: "example.com"))
    }

    @Test func neverKeepsAcrossSharedHosting() {
        let keep = CleanupKeepList(urls: [URL(string: "https://me.github.io/")!])
        #expect(keep.keeps(domain: "me.github.io"))
        #expect(!keep.keeps(domain: "someone-else.github.io"))
    }

    // MARK: Estimate

    @Test func addsUpOnlyKnownSizes() {
        let full = estimate()
        #expect(full.bytes(of: [.cache, .siteData]) == 290 * mb)
        #expect(full.bytes(of: [.history, .downloads]) == nil)
        #expect(full.bytes(of: [.cache, .history]) == 210 * mb)
        #expect(estimate(cache: nil, siteData: nil).bytes(of: [.cache, .siteData]) == nil)
    }

    @Test func knowsWhenThereIsNothing() {
        let empty = estimate(cache: 0, siteData: 0, cookies: 0, history: 0, downloads: 0)
        var cleared = empty
        cleared.amounts[.cache]?.count = 0
        cleared.amounts[.siteData]?.count = 0
        cleared.amounts[.cookies] = .init(bytes: 0, count: 0)
        #expect(!cleared.hasSomething(in: Set(CleanupItem.allCases)))
        #expect(estimate().hasSomething(in: [.downloads]))
        // Not measured yet counts as something, so the button isn't stuck off.
        #expect(CleanupEstimate().hasSomething(in: [.cache]))
    }

    @Test func sharesAreLargestFirstAndAddUp() {
        let shares = estimate().shares()
        #expect(shares.map(\.item) == [.cache, .siteData, .cookies])
        #expect(abs(shares.map(\.fraction).reduce(0, +) - 1) < 0.0001)
        #expect(estimate(cache: nil, siteData: nil).shares().isEmpty)
    }

    @Test func rowsSaySizeOrCount() {
        let full = estimate()
        #expect(CleanupEstimate.detail(for: .cookies, full[.cookies]!) == "40 sites")
        #expect(CleanupEstimate.detail(for: .history, full[.history]!).hasSuffix("pages"))
        #expect(CleanupEstimate.detail(for: .downloads, .init(count: 1)) == "1 file")
        #expect(CleanupEstimate.detail(for: .cache, .init(bytes: nil, count: 1)) == "1 site")
        #expect(CleanupEstimate.detail(for: .cache, .init(bytes: 0, count: 0)) == "Nothing")
        #expect(CleanupEstimate.detail(for: .cache, full[.cache]!).hasSuffix("MB"))
    }

    // MARK: Words

    @Test func summarySaysWhatIsReady() {
        let full = estimate()
        let ready = CleanupSummary.ready(full, items: [.cache], range: .allTime)
        #expect(ready.headline == CleanupEstimate.size(210 * mb))
        #expect(ready.caption == "Ready to clean")
        #expect(CleanupSummary.ready(full, items: [.cache], range: .today).caption == "At most, from today")
        #expect(CleanupSummary.ready(full, items: [], range: .allTime).headline == "Pick something")
        let unsized = CleanupSummary.ready(full, items: [.history, .downloads], range: .lastHour)
        #expect(unsized == CleanupSummary(headline: "Ready", caption: "History and downloads list, from the last hour"))
        let none = estimate(history: 0, downloads: 0)
        #expect(CleanupSummary.ready(none, items: [.history, .downloads], range: .allTime).headline == "All clean")
    }

    @Test func summarySaysWhatWasFreed() {
        let freed = CleanupSummary.cleaned(freed: 210 * mb, items: [.cache, .cookies, .downloads])
        #expect(freed.headline == "Freed \(CleanupEstimate.size(210 * mb))")
        #expect(freed.caption == "All clean. Cache, cookies and downloads list cleared")
        #expect(CleanupSummary.cleaned(freed: nil, items: [.history]).headline == "All clean")
        #expect(CleanupSummary.cleaned(freed: 0, items: [.history]).caption == "History cleared")
    }

    @Test func buttonNamesTheSizeOnlyForEverything() {
        let full = estimate()
        #expect(CleanupSummary.buttonTitle(full, items: [.cache], range: .allTime) == "Clean \(CleanupEstimate.size(210 * mb))")
        #expect(CleanupSummary.buttonTitle(full, items: [.cache], range: .today) == "Clean")
        #expect(CleanupSummary.buttonTitle(full, items: [.history], range: .allTime) == "Clean")
    }

    // MARK: Settings

    @Test func picksSurviveAndUnknownItemsAreSkipped() throws {
        var picks = CleanupSettings()
        #expect(picks.items == [.cache, .downloads])
        picks.items = [.cookies, .history]
        picks.range = .lastWeek
        picks.keepsFavorites = false
        let data = try JSONEncoder().encode(picks)
        #expect(try JSONDecoder().decode(CleanupSettings.self, from: data) == picks)

        let newer = #"{"items":["cache","passwords"],"range":"someday"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(CleanupSettings.self, from: newer)
        #expect(decoded.items == [.cache])
        #expect(decoded.range == .allTime)
        #expect(decoded.keepsFavorites)

        var settings = BrowserSettings()
        settings.cleanup.items = [.siteData]
        let round = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(round.cleanup.items == [.siteData])
    }

    @Test func historyCountFollowsTheRange() async throws {
        let db = try LibraryDatabase(url: nil)
        let now = Date()
        try await db.recordVisit(url: URL(string: "https://old.example/")!, title: "", typed: false,
                                 at: now.addingTimeInterval(-7200))
        try await db.recordVisit(url: URL(string: "https://new.example/")!, title: "", typed: false, at: now)
        #expect(try await db.historyCount(since: nil) == 2)
        #expect(try await db.historyCount(since: now.addingTimeInterval(-3600)) == 1)
    }

    @Test func cleanUpIsATool() {
        #expect(WispTool.cleanUp.category == .privacy)
        #expect(WispTool.cleanUp.keywords.contains("cookies"))
        #expect(ShortcutPreset.arc.shortcut(for: .cleanUp) == KeyShortcut(.delete, [.shift, .command]))
        #expect(ShortcutPreset.chrome.shortcut(for: .clearHistory) == nil)
    }
}
