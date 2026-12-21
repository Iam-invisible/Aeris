import BrowserCore
import Foundation
import Testing

struct EverydayTests {
    @Test @MainActor func duplicatesRespectVisiblePinnedAndSplitTabs() {
        let store = TabStore()
        let url = URL(string: "https://example.test/article?a=1")!
        let tabs = (0..<6).map { _ in BrowserTab(url: url) }
        for tab in tabs { store.add(tab) }
        store.setPinned(tabs[0].id, true)
        store.makeSplit(tabs[1].id, with: tabs[2].id, onLeft: true)
        store.select(tabs[3].id)
        tabs[4].isAudible = true
        store.add(BrowserTab(url: URL(string: "https://example.test/article?a=2")), select: false)
        #expect(store.duplicateCandidates() == [tabs[5].id])
        tabs[5].isLoading = true
        #expect(store.duplicateCandidates().isEmpty)
    }

    @Test @MainActor func explicitSortingAndFormattedLists() {
        let store = TabStore()
        let a = BrowserTab(url: URL(string: "https://z.test/a?utm_source=example"), title: "Note [1]")
        let b = BrowserTab(url: URL(string: "https://a.test/b"), title: "Second")
        let pin = BrowserTab(url: URL(string: "https://zz.test/"), isPinned: true)
        for tab in [pin, a, b] { store.add(tab) }
        a.openedAt = .distantPast
        b.openedAt = .now
        store.sortTabs(.domain)
        #expect(store.orderedTabs.map(\.id) == [pin.id, b.id, a.id])
        store.sortTabs(.oldest)
        #expect(store.regularTabs.first === a)
        store.sortTabs(.newest)
        #expect(store.regularTabs.first === b)
        store.sortTabs(.memory, bytes: [a.id: 4, b.id: 2])
        #expect(store.regularTabs.first === a)
        #expect(store.selectedTab === b)
        let list = store.formattedLinks([b.id, a.id], clean: true, markdown: true)
        #expect(list == "- [Note \\[1\\]](<https://z.test/a>)\n- [Second](<https://a.test/b>)")
        a.mark = TabMark(icon: "📚", color: "Blue")
        _ = store.close(a.id)
        let closed = store.popClosed()
        #expect(closed?.mark == a.mark)
        #expect(closed?.openedAt == .distantPast)
    }

    @Test func calculationResultsAndHistory() throws {
        #expect(Calculation("2 + 3 × 4")?.answer == "14")
        #expect(Calculation("sqrt(81) + 2^3")?.answer == "17")
        #expect(Calculation("1 / 0") == nil)
        #expect(Calculation("2x") == nil)
        #expect(Calculation("1=2") == nil)
        var history: [Calculation] = []
        for i in 0...55 { history = try #require(Calculation("\(i)+1")).remembering(in: history) }
        history = try #require(Calculation("42+1")).remembering(in: history)
        #expect(history.count == 50)
        #expect(history.first?.answer == "43")
        #expect(history.filter { $0.expression == "42+1" }.count == 1)
    }

    @Test func schedulesStayWithOriginalProfile() throws {
        let now = Date.now
        var space = Space(name: "Courses", isolatesData: true)
        let url = URL(string: "https://files.test/reading.pdf")!
        #expect(DownloadPlan(url: url, when: now, space: space, now: now) == nil)
        #expect(DownloadPlan(url: URL(string: "file:///a")!, when: now + 10, space: space, now: now) == nil)
        let plan = try #require(DownloadPlan(url: url, when: now + 10, space: space, now: now))
        #expect(!plan.ready(in: space, unlocked: true, now: now))
        #expect(!plan.ready(in: space, unlocked: false, now: now + 11))
        #expect(plan.ready(in: space, unlocked: true, now: now + 10))
        #expect(!plan.ready(in: Space(name: "Other", isolatesData: true), unlocked: true, now: now + 11))
        space.isolatesData = false
        #expect(!plan.ready(in: space, unlocked: true, now: now + 11))
    }

    @Test func spaceRoundTripAndWindowRecovery() throws {
        var space = Space(name: "Research")
        space.isLocked = true
        let left = TabSnapshot(id: UUID(), url: URL(string: "https://a.test"), title: "A", isPinned: false,
                               interactionState: Data([123]), mark: TabMark(icon: "⭐️", color: "Red"))
        let right = TabSnapshot(id: UUID(), url: URL(string: "https://b.test"), title: "B", isPinned: false,
                                interactionState: nil)
        let part = SpaceTabsSnapshot(spaceID: space.id, tabs: [left, right], selectedTabID: left.id,
                                     recentOrder: [left.id, right.id], splits: [TabSplit(left: left.id, right: right.id, fraction: 0.37)])
        let window = WindowSnapshot(id: UUID(), tabs: [], selectedTabID: nil, recentOrder: [], frame: .zero,
                                    isSidebarVisible: false, spaces: [part], currentSpaceID: space.id).forReopening()
        #expect(window.spaces?.first?.splits == part.splits)
        #expect(window.spaces?.first?.tabs.first?.interactionState == nil)
        #expect(window.currentSpaceID == space.id && window.isSidebarVisible == false)
        var original = SpaceTransfer(space: space, parts: [part])
        original.cards = [CanvasCard(content: .note("Sample"), title: "", center: .zero)]
        original.tasks = [DailyCheck("Finish reading")]
        original.live = [LiveTab(url: left.url!, title: "Example", selector: "h1", text: "Page title")]
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SpaceTransfer.self, from: data)
        let copy = try #require(decoded.freshCopy())
        #expect(copy.tasks == original.tasks && copy.cards == original.cards && copy.live[0].paused)
        #expect(!copy.space.isLocked && copy.space.id != space.id && copy.layout.spaceID == copy.space.id)
        #expect(copy.layout.tabs[0].mark == left.mark && copy.layout.tabs[0].interactionState == nil)
        #expect(copy.layout.selectedTabID == copy.layout.tabs[0].id && copy.layout.selectedTabID != left.id)
        #expect(copy.layout.splits?.first?.right == copy.layout.tabs[1].id)
        #expect(copy.layout.splits?.first?.fraction == 0.37)
        original.layout.tabs.append(left)
        #expect(original.freshCopy() == nil)
        var invalid = decoded
        invalid.layout.tabs[0].url = URL(string: "file:///sample")
        #expect(!invalid.valid)
        invalid = decoded
        invalid.layout.tabs[1].interactionState = Data([1])
        #expect(!invalid.valid)
    }

    @Test func newActionsCanTakeExistingShortcuts() {
        let map = ShortcutMap(preset: .arc)
        let result = map.assigning(KeyShortcut("1"), to: .showCalculator)
        #expect(result.removedFrom == .tabNumber1)
        let changed = ShortcutMap(preset: .arc, overrides: result.overrides)
        #expect(changed.shortcut(for: .tabNumber1) == nil)
        #expect(changed.action(using: KeyShortcut("1")) == .showCalculator)
        #expect(changed.shortcut(for: .copyLink) == KeyShortcut("c", [.command, .shift]))
    }
}
