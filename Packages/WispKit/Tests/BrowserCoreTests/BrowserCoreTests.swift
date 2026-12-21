import Foundation
import Testing
@testable import BrowserCore

@Suite("URL input")
struct URLInputTests {
    @Test(arguments: [
        ("apple.com", "https://apple.com"),
        ("www.apple.com/mac?x=1", "https://www.apple.com/mac?x=1"),
        ("https://example.org/a b", nil),
        ("http://example.org", "http://example.org"),
        ("localhost:3000", "http://localhost:3000"),
        ("192.168.1.1", "http://192.168.1.1"),
        ("myapp.test/login", "http://myapp.test/login"),
        ("about:blank", "about:blank"),
    ] as [(String, String?)])
    func resolvesURLs(input: String, expected: String?) {
        guard case .url(let url) = URLInputResolver.resolve(input) else {
            Issue.record("\(input) should resolve to a URL")
            return
        }
        if let expected { #expect(url.absoluteString == expected) }
    }

    @Test(arguments: ["best pizza near me", "hello", "a.b", "swift 6.4", "localhost:abc", "-bad-.com"])
    func resolvesSearches(input: String) {
        guard case .search = URLInputResolver.resolve(input) else {
            Issue.record("\(input) should be a search")
            return
        }
    }

    @Test func emptyIsNil() {
        #expect(URLInputResolver.resolve("   ") == nil)
    }

    @Test func searchEncodesSpecialCharacters() {
        let url = SearchEngine.google.searchURL(for: "c++ & rust")
        #expect(url.absoluteString == "https://www.google.com/search?q=c%2B%2B%20%26%20rust")
    }

    @Test func normalizedKeyIgnoresSchemeWWWAndTrailingSlash() {
        let a = URLInputResolver.normalizedKey(URL(string: "https://www.github.com/")!)
        let b = URLInputResolver.normalizedKey(URL(string: "http://github.com")!)
        #expect(a == b)
    }
}

@Suite("Tabs")
@MainActor
struct TabStoreTests {
    func makeStore(_ names: [String]) -> (TabStore, [String: BrowserTab]) {
        let store = TabStore()
        var map: [String: BrowserTab] = [:]
        for name in names {
            let tab = BrowserTab(url: URL(string: "https://\(name).com"), title: name)
            map[name] = tab
            store.add(tab)
        }
        return (store, map)
    }

    /// ChatGPT's acceptance test: visit A, B, C. Two quick Control-Tabs go to B and back to C.
    /// From C, hold Control and press Tab twice, then release to land on A.
    @Test func controlTabRecentlyUsed() {
        let (store, t) = makeStore(["A", "B", "C"])
        #expect(store.selectedID == t["C"]!.id)

        func quickControlTab() {
            var s = TabSwitcherState(order: store.recentOrder)
            s.advance()
            store.select(s.current!)
        }
        quickControlTab()
        #expect(store.selectedID == t["B"]!.id)
        quickControlTab()
        #expect(store.selectedID == t["C"]!.id)

        var held = TabSwitcherState(order: store.recentOrder)
        held.advance()
        held.advance()
        store.select(held.current!)
        #expect(store.selectedID == t["A"]!.id)
    }

    @Test func closingSelectsMostRecentlyUsed() {
        let (store, t) = makeStore(["A", "B", "C"])
        store.select(t["A"]!.id)
        store.select(t["C"]!.id)
        store.close(t["C"]!.id)
        #expect(store.selectedID == t["A"]!.id)
    }

    @Test func reopenClosedTab() {
        let (store, t) = makeStore(["A", "B"])
        store.close(t["A"]!.id)
        let closed = store.popClosed()
        #expect(closed?.url?.host() == "A.com")
        #expect(closed?.index == 0)
        #expect(store.popClosed() == nil)
    }

    @Test func placementStartGoesBelowPinned() {
        let (store, t) = makeStore(["A", "B"])
        store.setPinned(t["B"]!.id, true)
        let new = BrowserTab(title: "N")
        store.add(new, placement: .start)
        #expect(store.orderedTabs.map(\.title) == ["B", "N", "A"])
    }

    @Test func dragReorderAndPinning() {
        let (store, t) = makeStore(["A", "B", "C"])
        store.move(t["C"]!.id, to: t["A"]!.id)
        #expect(store.orderedTabs.map(\.title) == ["C", "A", "B"])
        store.move(t["C"]!.id, to: t["B"]!.id)
        #expect(store.orderedTabs.map(\.title) == ["A", "B", "C"])
        store.moveToSection(t["B"]!.id, pinned: true)
        #expect(store.orderedTabs.map(\.title) == ["B", "A", "C"])
        #expect(t["B"]!.isPinned)
        // Dragging a pinned tab onto a regular one unpins it.
        store.move(t["B"]!.id, to: t["C"]!.id)
        #expect(!t["B"]!.isPinned)
        #expect(store.orderedTabs.map(\.title) == ["A", "C", "B"])
    }

    @Test func numberShortcuts() {
        let (store, t) = makeStore(["A", "B", "C"])
        store.selectNumber(1)
        #expect(store.selectedID == t["A"]!.id)
        store.selectNumber(9)
        #expect(store.selectedID == t["C"]!.id)
        store.selectAdjacent(1)
        #expect(store.selectedID == t["A"]!.id)
    }
}

@Suite("Command bar")
struct CommandSuggestionTests {
    let window = UUID()
    func info(_ title: String, _ url: String) -> OpenTabInfo {
        OpenTabInfo(windowID: window, tabID: UUID(), title: title, url: URL(string: url))
    }

    @Test func exactOpenTabComesFirst() {
        let gh = info("GitHub", "https://github.com/")
        let result = CommandSuggestionBuilder.suggestions(for: "github.com", sources: .init(openTabs: [gh]), engine: .google)
        #expect(result.first == .switchToTab(gh))
        #expect(result.contains(.open(URL(string: "https://github.com")!)))
    }

    @Test func searchFirstWhenNoExactMatch() {
        let docs = info("Swift docs", "https://swift.org/documentation")
        let result = CommandSuggestionBuilder.suggestions(for: "swift", sources: .init(openTabs: [docs]), engine: .duckDuckGo)
        #expect(result.first == .search(query: "swift", engine: .duckDuckGo))
        #expect(result.contains(.switchToTab(docs)))
    }

    @Test func emptyShowsRecentTabs() {
        let tabs = (0..<10).map { info("T\($0)", "https://t\($0).com") }
        let result = CommandSuggestionBuilder.suggestions(for: "", sources: .init(openTabs: tabs), engine: .google)
        #expect(result.count == 6)
    }
}

@Suite("Persistence")
struct PersistenceTests {
    @Test func settingsToleratesMissingKeys() throws {
        let json = #"{"layout":"compactBottom"}"#.data(using: .utf8)!
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: json)
        #expect(settings.layout == .compactBottom)
        #expect(settings.motion == .standard)
        #expect(settings.searchEngine == .google)
    }

    @Test func sessionRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-session-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let tab = TabSnapshot(id: UUID(), url: URL(string: "https://a.com"), title: "A", isPinned: true,
                              interactionState: Data([1, 2, 3]))
        let snapshot = SessionSnapshot(windows: [WindowSnapshot(id: UUID(), tabs: [tab], selectedTabID: tab.id,
                                                                recentOrder: [tab.id],
                                                                frame: CGRect(x: 1, y: 2, width: 3, height: 4),
                                                                isSidebarVisible: true)])
        let file = SessionFile(url: url)
        try file.save(snapshot)
        #expect(file.load() == snapshot)
    }
}

@Suite("Tab sleep policy")
struct TabSleepPolicyTests {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

    func tab(_ minutesIdle: Double, selected: Bool = false, loading: Bool = false) -> TabSleepCandidate {
        TabSleepCandidate(id: UUID(), lastActive: now.addingTimeInterval(-minutesIdle * 60),
                          isSelected: selected, isLoading: loading)
    }

    @Test func sleepsOnlyIdleBackgroundTabs() {
        let old = tab(45), recent = tab(10), selected = tab(90, selected: true), loading = tab(90, loading: true)
        let result = TabSleepPolicy.tabsToSleep([old, recent, selected, loading], now: now, timeout: .thirtyMinutes,
                                                pressure: .normal, maxAwakeBackgroundTabs: 10)
        #expect(result == [old.id])
    }

    @Test func neverMeansNever() {
        let result = TabSleepPolicy.tabsToSleep([tab(500)], now: now, timeout: .never,
                                                pressure: .critical, maxAwakeBackgroundTabs: 0)
        #expect(result.isEmpty)
    }

    @Test func overBudgetSleepsOldestButRespectsGracePeriod() {
        let tabs = [tab(0.5), tab(3), tab(2), tab(5)]
        let result = TabSleepPolicy.tabsToSleep(tabs, now: now, timeout: .twoHours,
                                                pressure: .normal, maxAwakeBackgroundTabs: 1)
        // Oldest first; the 30-second-old tab is still in its grace period, so 1 stays over budget.
        #expect(result == [tabs[3].id, tabs[1].id, tabs[2].id])
    }

    @Test func memoryPressureShortensTimeout() {
        let tabs = [tab(6), tab(0.5)]
        let warning = TabSleepPolicy.tabsToSleep(tabs, now: now, timeout: .oneHour, pressure: .warning,
                                                 maxAwakeBackgroundTabs: 10)
        #expect(warning == [tabs[0].id])
        let critical = TabSleepPolicy.tabsToSleep(tabs, now: now, timeout: .oneHour, pressure: .critical,
                                                  maxAwakeBackgroundTabs: 10)
        #expect(critical == [tabs[0].id, tabs[1].id])
    }

    @Test func busyTabsCountTowardBudgetButAreSkipped() {
        let busy = TabSleepCandidate(id: UUID(), lastActive: now.addingTimeInterval(-600), isSelected: false,
                                     isLoading: false, isBusy: true)
        let a = tab(5), b = tab(3)
        let result = TabSleepPolicy.tabsToSleep([busy, a, b], now: now, timeout: .twoHours,
                                                pressure: .normal, maxAwakeBackgroundTabs: 1)
        #expect(result == [a.id, b.id])
    }

    @Test func trimsBackgroundTabsAfterTwoMinutes() {
        let old = tab(3), recent = tab(1), selected = tab(30, selected: true), loading = tab(30, loading: true)
        let result = TabSleepPolicy.tabsToTrim([old, recent, selected, loading], now: now, pressure: .normal)
        #expect(result == [old.id])
    }

    @Test func memoryPressureTrimsSoonerAndThenEverything() {
        let recent = tab(0.2), selected = tab(0.2, selected: true), loading = tab(5, loading: true)
        let tabs = [recent, selected, loading]
        #expect(TabSleepPolicy.tabsToTrim(tabs, now: now, pressure: .warning) == [recent.id])
        #expect(TabSleepPolicy.tabsToTrim(tabs, now: now, pressure: .critical) == [recent.id, selected.id])
    }

    @Test func budgetScalesWithMemory() {
        #expect(TabSleepPolicy.awakeBudget(physicalMemory: 8 << 30) == 4)
        #expect(TabSleepPolicy.awakeBudget(physicalMemory: 16 << 30) == 8)
        #expect(TabSleepPolicy.awakeBudget(physicalMemory: 64 << 30) == 12)
    }

    @MainActor @Test func leavingATabStartsItsIdleClock() async throws {
        let store = TabStore()
        let first = BrowserTab(), second = BrowserTab()
        store.add(first, placement: .end, select: true)
        store.add(second, placement: .end, select: false)
        let before = first.lastActivated
        try await Task.sleep(for: .milliseconds(5))
        store.select(second.id)
        #expect(first.lastActivated > before)
    }
}

@Suite("Prefetch policy")
struct PrefetchPolicyTests {
    let github = URL(string: "https://github.com/")!

    func entry(_ url: URL, visits: Int, typed: Int) -> HistoryEntry {
        HistoryEntry(id: 1, url: url, title: "", visitCount: visits, typedCount: typed, lastVisit: .now)
    }

    @Test func preconnectStopsOnlyForBatteryDataAndCriticalMemory() {
        #expect(PrefetchPolicy.allowsPreconnect(.standard, SystemConditions()))
        #expect(PrefetchPolicy.allowsPreconnect(.standard, SystemConditions(expensiveNetwork: true)))
        #expect(!PrefetchPolicy.allowsPreconnect(.off, SystemConditions()))
        #expect(!PrefetchPolicy.allowsPreconnect(.fast, SystemConditions(lowPowerMode: true)))
        #expect(!PrefetchPolicy.allowsPreconnect(.fast, SystemConditions(constrainedNetwork: true)))
        #expect(!PrefetchPolicy.allowsPreconnect(.fast, SystemConditions(memoryPressure: .critical)))
    }

    @Test func prerenderNeedsFastLevelAndIdealConditions() {
        #expect(PrefetchPolicy.allowsPrerender(.fast, SystemConditions()))
        #expect(!PrefetchPolicy.allowsPrerender(.standard, SystemConditions()))
        #expect(!PrefetchPolicy.allowsPrerender(.fast, SystemConditions(expensiveNetwork: true)))
        #expect(!PrefetchPolicy.allowsPrerender(.fast, SystemConditions(memoryPressure: .warning)))
    }

    @Test func prerendersOnlyConfidentAddresses() {
        let typed = [entry(github, visits: 1, typed: 1)]
        #expect(PrefetchPolicy.prerenderCandidate(top: .open(github), typedText: "gi", history: typed, bookmarks: []) == github)
        // Seen once, never typed: not confident.
        let once = [entry(github, visits: 1, typed: 0)]
        #expect(PrefetchPolicy.prerenderCandidate(top: .open(github), typedText: "gi", history: once, bookmarks: []) == nil)
        // Frequent visits count.
        let frequent = [entry(github, visits: 5, typed: 0)]
        #expect(PrefetchPolicy.prerenderCandidate(top: .page(url: github, title: "", source: .history),
                                                  typedText: "gith", history: frequent, bookmarks: []) == github)
        // Bookmarks are always confident.
        let mark = Bookmark(id: 1, url: URL(string: "https://www.github.com")!, title: "", isFavorite: false, position: 0, created: .now)
        #expect(PrefetchPolicy.prerenderCandidate(top: .open(github), typedText: "gi", history: [], bookmarks: [mark]) == github)
        // One character is too early; searches never.
        #expect(PrefetchPolicy.prerenderCandidate(top: .open(github), typedText: "g", history: typed, bookmarks: []) == nil)
        #expect(PrefetchPolicy.prerenderCandidate(top: .search(query: "github", engine: .google), typedText: "github",
                                                  history: typed, bookmarks: []) == nil)
    }
}
