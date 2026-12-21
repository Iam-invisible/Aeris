import Foundation
import Testing
@testable import BrowserCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private let gigabyte: UInt64 = 1_073_741_824
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private func candidate(_ minutesAgo: Double, selected: Bool = false, busy: Bool = false,
                       id: UUID = UUID()) -> TabSleepCandidate {
    TabSleepCandidate(id: id, lastActive: now.addingTimeInterval(-minutesAgo * 60), isSelected: selected,
                      isLoading: false, isBusy: busy)
}

@Suite("Memory budget")
struct MemoryBudgetTests {
    @Test func underBudgetSleepsNothing() {
        let tabs = [candidate(30), candidate(60)]
        #expect(MemoryBudgetPolicy.tabsToSleep(tabs, footprints: [:], used: gigabyte, budget: 2 * gigabyte, now: now).isEmpty)
    }

    @Test func overBudgetSleepsOldestUntilUnderTarget() {
        let old = candidate(90), middle = candidate(30), recent = candidate(5)
        let footprints = [old.id: 400_000_000 as UInt64, middle.id: 400_000_000, recent.id: 400_000_000]
        // 2.2 GB used of 2 GB; the target is 85% (1.7 GB), so two 400 MB tabs go.
        let used = UInt64(2.2 * Double(gigabyte))
        let chosen = MemoryBudgetPolicy.tabsToSleep([recent, old, middle], footprints: footprints, used: used,
                                                    budget: 2 * gigabyte, now: now)
        #expect(chosen == [old.id, middle.id])
    }

    @Test func neverSleepsSelectedBusyOrJustLeftTabs() {
        let selected = candidate(120, selected: true), busy = candidate(100, busy: true), fresh = candidate(0.5)
        let chosen = MemoryBudgetPolicy.tabsToSleep([selected, busy, fresh], footprints: [:], used: 4 * gigabyte,
                                                    budget: gigabyte, now: now)
        #expect(chosen.isEmpty)
    }

    @Test func unknownFootprintsUseTheAverage() {
        let a = candidate(60), b = candidate(50), c = candidate(40)
        // Only a's size is known (1 GB); the rest count as 1 GB too, so one tab is enough to get under 85% of 3 GB.
        let chosen = MemoryBudgetPolicy.tabsToSleep([a, b, c], footprints: [a.id: gigabyte], used: 3 * gigabyte + 1,
                                                    budget: 3 * gigabyte, now: now)
        #expect(chosen == [a.id])
    }

    @Test func gaugeLevelsAndText() {
        #expect(MemoryBudgetPolicy.level(used: gigabyte / 2, budget: gigabyte) == .comfortable)
        #expect(MemoryBudgetPolicy.level(used: gigabyte * 8 / 10, budget: gigabyte) == .near)
        #expect(MemoryBudgetPolicy.level(used: gigabyte + 1, budget: gigabyte) == .over)
        #expect(MemoryBudgetPolicy.fraction(used: 3 * gigabyte, budget: gigabyte) == 1)
        #expect(MemoryBudgetPolicy.usageText(used: gigabyte * 3 / 2, budget: 2 * gigabyte) == "1.5 GB of 2 GB")
        #expect(MemoryBudgetPolicy.usageText(used: 600 * 1_048_576, budget: gigabyte) == "600 MB of 1 GB")
    }

    @Test func choicesFitTheMac() {
        let eightGBMac = MemoryBudget.choices(physicalMemory: 8 * gigabyte)
        #expect(eightGBMac == [.off, .oneGB, .twoGB, .threeGB, .fourGB])
        #expect(MemoryBudget.choices(physicalMemory: gigabyte).contains(.oneGB))
    }

    @Test func oldSettingsDecodeWithBudgetOff() throws {
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(settings.memoryBudget == .off)
        #expect(settings.batterySaver)
        #expect(settings.handoff)
        #expect(settings.siteLimits.isEmpty)
    }
}

@Suite("Battery saver")
struct BatterySaverTests {
    @Test func shortensTimeoutOnBatteryOnly() {
        #expect(BatterySaverPolicy.timeout(1800, onBattery: true) == 300)
        #expect(BatterySaverPolicy.timeout(1800, onBattery: false) == 1800)
        #expect(BatterySaverPolicy.timeout(120, onBattery: true) == 120)
        #expect(BatterySaverPolicy.timeout(nil, onBattery: true) == nil)
    }

    @Test func trimsEveryBackgroundTabOnBattery() {
        #expect(BatterySaverPolicy.trimPressure(.normal, onBattery: true) == .warning)
        #expect(BatterySaverPolicy.trimPressure(.normal, onBattery: false) == .normal)
        #expect(BatterySaverPolicy.trimPressure(.critical, onBattery: true) == .critical)
    }

    @Test func creditsTimeUntilTheNormalTimeout() {
        #expect(BatterySaverPolicy.awakeMinutesAvoided(idle: 300, normalTimeout: 1800) == 25)
        #expect(BatterySaverPolicy.awakeMinutesAvoided(idle: 300, normalTimeout: nil) == 55)
        #expect(BatterySaverPolicy.awakeMinutesAvoided(idle: 4000, normalTimeout: 7200) == 0)
    }

    @Test func savingsStartOverEachDay() {
        var savings = BatterySavings()
        savings.credit(100, on: now, calendar: utc)
        // 100 tab-minutes × 0.3 W / 6 W = 5 minutes.
        #expect(savings.minutesSaved(on: now, calendar: utc) == 5)
        #expect(savings.summary(on: now, calendar: utc) == "About 5 minutes of battery saved today")
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(savings.minutesSaved(on: tomorrow, calendar: utc) == 0)
        savings.credit(5, on: tomorrow, calendar: utc)
        #expect(savings.tabMinutes == 5)
        #expect(savings.summary(on: tomorrow, calendar: utc) == nil)
    }

    @Test func dayKeys() {
        #expect(DayKey.key(for: Date(timeIntervalSince1970: 0), calendar: utc) == "1970-01-01")
        #expect(DayKey.keys(endingAt: Date(timeIntervalSince1970: 86_400), count: 2, calendar: utc)
            == ["1970-01-02", "1970-01-01"])
    }
}

@Suite("Page watch")
struct PageWatchTests {
    private func watch() -> PageWatch {
        PageWatch(url: URL(string: "https://shop.example/item")!, selector: ".price", title: "Item",
                  value: "  $12.99\n ", created: now)
    }

    @Test func normalizesWhitespace() {
        #expect(watch().lastValue == "$12.99")
        #expect(PageWatchText.normalized(String(repeating: "a", count: 200)).count == PageWatchText.maxLength + 1)
    }

    @Test func reportsChangesOnly() {
        var w = watch()
        let same = w.record("$12.99 ", at: now)
        #expect(same == nil)
        #expect(w.lastChanged == nil)
        let changed = w.record("$10.99", at: now)
        #expect(changed == "$12.99")
        #expect(w.lastValue == "$10.99")
        #expect(w.lastChanged == now)
        let empty = w.record("", at: now)
        #expect(empty == nil) // an empty element isn't a change
        #expect(PageWatchText.change(from: "$12.99", to: "$10.99") == "$12.99 → $10.99")
    }

    @Test func missingElementsCountAsFailures() {
        var w = watch()
        for _ in 0..<PageWatchSchedule.lostAfter { _ = w.record(nil, at: now) }
        #expect(w.isLost)
        #expect(PageWatchSchedule.nextCheck(for: w) == now.addingTimeInterval(86_400))
        _ = w.record("$9", at: now)
        #expect(!w.isLost)
    }

    @Test func schedule() {
        var early = watch(), late = watch()
        early.lastChecked = now.addingTimeInterval(-7200)
        late.lastChecked = now.addingTimeInterval(-600)
        #expect(PageWatchSchedule.due([late, early], now: now) == [early.id])
        #expect(PageWatchSchedule.nextWake([late, early]) == now.addingTimeInterval(-3600))
        #expect(PageWatchSchedule.nextWake([]) == nil)
    }

    @Test func fileSkipsUnreadableEntries() throws {
        let good = try JSONEncoder().encode(PageWatchesFile(watches: [watch()]))
        var json = try #require(JSONSerialization.jsonObject(with: good) as? [String: Any])
        json["watches"] = (json["watches"] as! [Any]) + [["id": "nope"]]
        let decoded = try JSONDecoder().decode(PageWatchesFile.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.watches.count == 1)
    }
}

@Suite("Site time limits")
struct SiteTimeLimitTests {
    private let youtube = SiteTimeLimit(site: "youtube.com", minutes: 20)

    @Test func matchesSubdomainsAndMostSpecific() {
        let limits = [youtube, SiteTimeLimit(site: "music.youtube.com", minutes: 60)]
        #expect(SiteTimeLimit.limit(for: URL(string: "https://m.youtube.com/watch")!, in: limits) == youtube)
        #expect(SiteTimeLimit.limit(for: URL(string: "https://music.youtube.com/")!, in: limits)?.minutes == 60)
        #expect(SiteTimeLimit.limit(for: URL(string: "https://example.com/")!, in: limits) == nil)
    }

    @Test func usesUpTheDayThenStartsOver() {
        var ledger = SiteTimeLedger()
        var crossed = false
        for _ in 0..<79 { crossed = ledger.record(15, on: youtube, at: now, calendar: utc) || crossed }
        #expect(!crossed)
        #expect(ledger.remaining(youtube, at: now, calendar: utc) == 15)
        let eightieth = ledger.record(15, on: youtube, at: now, calendar: utc)
        #expect(eightieth) // the 80th quarter-minute uses up the day
        let again = ledger.record(15, on: youtube, at: now, calendar: utc)
        #expect(!again) // only reported once
        #expect(ledger.isOver(youtube, at: now, calendar: utc))
        #expect(ledger.usageText(youtube, at: now, calendar: utc) == "20 of 20 minutes today")
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(!ledger.isOver(youtube, at: tomorrow, calendar: utc))
        #expect(ledger.used(youtube, at: tomorrow, calendar: utc) == 0)
    }

    @Test func fiveMoreMinutes() {
        var ledger = SiteTimeLedger()
        ledger.record(120, on: SiteTimeLimit(site: "x.com", minutes: 1), at: now, calendar: utc)
        let x = SiteTimeLimit(site: "x.com", minutes: 1)
        #expect(ledger.isOver(x, at: now, calendar: utc))
        ledger.takeMoreTime(on: x, at: now, calendar: utc)
        #expect(ledger.remaining(x, at: now, calendar: utc) == 4 * 60)
    }

    @Test func longGapsDontCount() {
        var ledger = SiteTimeLedger()
        ledger.record(3600, on: youtube, at: now, calendar: utc)
        #expect(ledger.used(youtube, at: now, calendar: utc) == 120)
    }
}

@Suite("Calm presets")
struct BoostPresetTests {
    @Test func presetsMatchTheirSites() {
        let youtube = BoostPreset.presets(for: URL(string: "https://www.youtube.com/watch?v=1")!)
        #expect(youtube.map(\.id) == ["youtube-no-shorts", "youtube-no-recommendations"])
        #expect(BoostPreset.presets(forSite: "old.reddit.com").map(\.id) == ["reddit-just-the-thread"])
        #expect(BoostPreset.presets(for: URL(string: "https://example.com")!).isEmpty)
    }

    @Test func idsAreUniqueAndSelectorsNonEmpty() {
        #expect(Set(BoostPreset.all.map(\.id)).count == BoostPreset.all.count)
        for preset in BoostPreset.all {
            #expect(!preset.hiddenSelectors.isEmpty)
            #expect(preset.hiddenSelectors.allSatisfy { !$0.contains("{") && !$0.contains("}") })
        }
    }

    @Test func applyAndRemoveKeepHandZappedParts() {
        let presets = BoostPreset.presets(forSite: "youtube.com")
        var boost = Boost(site: "youtube.com", isEnabled: false, hiddenSelectors: ["#mine", "#related"])
        presets[0].apply(to: &boost)
        presets[1].apply(to: &boost)
        #expect(boost.isEnabled)
        #expect(presets.allSatisfy { $0.isApplied(in: boost) })
        #expect(boost.hiddenSelectors.filter { $0 == "#related" }.count == 1)
        presets[1].remove(from: &boost, keeping: presets)
        #expect(!presets[1].isApplied(in: boost))
        #expect(presets[0].isApplied(in: boost))
        #expect(boost.hiddenSelectors.contains("#mine"))
    }
}

@Suite("Weekly privacy card")
struct PrivacyWeekTests {
    @Test func countsTheLastSevenDays() {
        var stats = ShieldsStats(since: now)
        let tracker = URL(string: "https://ads.tracker.example/x")!
        for day in 0..<10 {
            stats.record(tracker, at: now.addingTimeInterval(-Double(day) * 86_400), calendar: utc)
        }
        let week = stats.week(endingAt: now, calendar: utc)
        #expect(stats.blocked == 10)
        #expect(week.blocked == 7)
        #expect(week.perDay == Array(repeating: 1, count: 7))
        #expect(week.topSites == ["tracker.example"])
        #expect(week.bytesSaved == 7 * 25_000)
    }

    @Test func oldStatsDecodeWithoutDays() throws {
        let json = #"{"blocked": 5, "since": 0, "sites": {"a.com": 5}}"#
        let stats = try JSONDecoder().decode(ShieldsStats.self, from: Data(json.utf8))
        #expect(stats.blocked == 5)
        #expect(stats.week(endingAt: now).blocked == 0)
    }

    @Test func timeSavedText() {
        #expect(PrivacyWeek(blocked: 10, perDay: [], topSites: []).timeSavedText == "Under a second")
        #expect(PrivacyWeek(blocked: 2000, perDay: [], topSites: []).timeSavedText == "About 40 seconds")
        #expect(PrivacyWeek(blocked: 30_000, perDay: [], topSites: []).timeSavedText == "About 10 minutes")
    }
}

@Suite("Compare tabs")
struct ComparisonTableTests {
    @Test func cleansTheModelsRows() {
        let table = ComparisonTable.make(columns: ["Phone A", "Phone B"], rows: [
            (label: "**Price**", values: ["$799", "$699", "extra"]),
            (label: "price", values: ["dup", "dup"]),
            (label: "Battery", values: ["20 hours"]),
            (label: "Color", values: ["n/a", "Unknown"]),
            (label: "", values: ["x", "y"]),
        ])
        #expect(table.rows.map(\.label) == ["Price", "Battery"])
        #expect(table.rows[0].values == ["$799", "$699"])
        #expect(table.rows[1].values == ["20 hours", "—"])
        #expect(table.markdown.hasPrefix("|  | Phone A | Phone B |\n| --- | --- | --- |\n| Price | $799 | $699 |"))
    }

    @Test func promptFitsEveryPage() {
        let long = String(repeating: "word ", count: 5000)
        let prompt = AssistantPrompts.comparePrompt(pages: [("A", long), ("B", long), ("C", long)], budget: 3000)
        #expect(prompt.contains("Page 3: C"))
        #expect(prompt.count < 3600)
    }

    @Test func compareIsOnlyOnRequest() {
        #expect(AssistantTool.compareTabs.supportedModes == [.off, .onRequest])
        #expect(AssistantModes()[.compareTabs] == .onRequest)
    }
}
