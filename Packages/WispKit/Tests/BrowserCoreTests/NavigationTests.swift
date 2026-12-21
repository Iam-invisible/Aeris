import Foundation
import Testing
@testable import BrowserCore

@Suite("Auto-archive")
struct AutoArchiveTests {
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

    func candidate(hoursIdle: Double, pinned: Bool = false, selected: Bool = false) -> ArchiveCandidate {
        ArchiveCandidate(id: UUID(), lastActive: now.addingTimeInterval(-hoursIdle * 3600), isPinned: pinned,
                         isSelected: selected)
    }

    @Test func archivesOnlyIdleUnpinnedBackgroundTabs() {
        let old = candidate(hoursIdle: 25)
        let fresh = candidate(hoursIdle: 2)
        let pinned = candidate(hoursIdle: 100, pinned: true)
        let selected = candidate(hoursIdle: 100, selected: true)
        let all = [old, fresh, pinned, selected]
        #expect(AutoArchivePolicy.tabsToArchive(all, now: now, timeout: .oneDay) == [old.id])
        #expect(AutoArchivePolicy.tabsToArchive(all, now: now, timeout: .twelveHours) == [old.id])
        #expect(AutoArchivePolicy.tabsToArchive(all, now: now, timeout: .oneWeek).isEmpty)
        #expect(AutoArchivePolicy.tabsToArchive(all, now: now, timeout: .never).isEmpty)
    }

    @Test func archiveListKeepsNewestAndPrunes() throws {
        let a = URL(string: "https://a.test")!, b = URL(string: "https://b.test")!
        var archive = TabArchive()
        archive.add([ArchivedTab(url: a, title: "A", spaceID: nil, archivedAt: now.addingTimeInterval(-40 * 86400))], now: now.addingTimeInterval(-40 * 86400))
        archive.add([ArchivedTab(url: b, title: "Bee docs", spaceID: nil, archivedAt: now)], now: now)
        // A is older than 30 days, so it's gone.
        #expect(archive.entries.map(\.title) == ["Bee docs"])
        // Archiving the same address again replaces the old entry.
        archive.add([ArchivedTab(url: b, title: "Bee docs 2", spaceID: nil, archivedAt: now)], now: now)
        #expect(archive.entries.map(\.title) == ["Bee docs 2"])
        #expect(archive.matching("bee 2").count == 1)
        #expect(archive.matching("b.test").count == 1)
        #expect(archive.matching("nope").isEmpty)
        #expect(archive.matching("  ").count == 1)

        let many = (0..<600).map { ArchivedTab(url: URL(string: "https://\($0).test")!, title: "\($0)", spaceID: nil, archivedAt: now) }
        archive.add(many, now: now)
        #expect(archive.entries.count == TabArchive.maxCount)
        #expect(archive.entries.first?.title == "0")

        let file = TabArchiveFile(url: FileManager.default.temporaryDirectory.appendingPathComponent("archive-\(UUID()).json"))
        try file.save(archive)
        #expect(file.load() == archive)
        try? FileManager.default.removeItem(at: file.url)
    }

    @Test func lastUsedTimeIsSaved() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let tab = TabSnapshot(id: UUID(), url: nil, title: "", isPinned: false, interactionState: nil, lastActivated: date)
        let decoded = try JSONDecoder().decode(TabSnapshot.self, from: JSONEncoder().encode(tab))
        #expect(decoded.lastActivated == date)
        #expect(BrowserSettings().autoArchive == .oneDay)
    }
}

@Suite("Link routing")
struct LinkRoutingTests {
    let work = Space(name: "Work")

    @Test func normalizesWhatPeopleType() {
        #expect(LinkRoutingRule.normalizedHost("https://www.GitHub.com/foo") == "github.com")
        #expect(LinkRoutingRule.normalizedHost(" docs.google.com ") == "docs.google.com")
        #expect(LinkRoutingRule.normalizedHost("not a host") == nil)
        #expect(LinkRoutingRule.normalizedHost("") == nil)
    }

    @Test func rulesSendLinksToSpaces() {
        let personal = Space(name: "Personal")
        let rules = [LinkRoutingRule(host: "google.com", spaceID: personal.id),
                     LinkRoutingRule(host: "docs.google.com", spaceID: work.id),
                     LinkRoutingRule(host: "gone.test", spaceID: UUID())]
        let spaces = [Space.home, work, personal]
        func route(_ url: String, _ target: ExternalLinkTarget = .newTab) -> LinkDestination {
            LinkRouter.destination(for: URL(string: url)!, rules: rules, spaces: spaces, defaultTarget: target)
        }
        #expect(route("https://docs.google.com/d/1") == .newTab(spaceID: work.id)) // most specific wins
        #expect(route("https://www.google.com/") == .newTab(spaceID: personal.id))
        #expect(route("https://mail.google.com/") == .newTab(spaceID: personal.id))
        #expect(route("https://notgoogle.com/") == .newTab(spaceID: nil))
        #expect(route("https://gone.test/") == .newTab(spaceID: nil)) // its Space was deleted
        #expect(route("https://example.com/", .miniWindow) == .miniWindow)
        #expect(route("https://docs.google.com/", .miniWindow) == .newTab(spaceID: work.id))
        #expect(route("file:///tmp/a.html", .miniWindow) == .miniWindow)
    }
}

@Suite("Split view")
@MainActor
struct SplitViewTests {
    func store(_ count: Int) -> (TabStore, [BrowserTab]) {
        let store = TabStore()
        let tabs = (0..<count).map { BrowserTab(url: URL(string: "https://\($0).test"), title: "\($0)") }
        for tab in tabs { store.add(tab) }
        return (store, tabs)
    }

    @Test func makingASplitPairsAndPlacesTabs() {
        let (store, t) = store(4)
        store.select(t[0].id)
        store.makeSplit(t[3].id, with: t[0].id, onLeft: false)
        #expect(store.orderedTabs.map(\.title) == ["0", "3", "1", "2"])
        #expect(store.selectedID == t[3].id)
        #expect(store.selectedSplit == TabSplit(left: t[0].id, right: t[3].id))
        // Selecting the partner keeps the split showing.
        store.select(t[0].id)
        #expect(store.selectedSplit != nil)
        store.select(t[1].id)
        #expect(store.selectedSplit == nil)
        // A tab can only be in one split.
        store.makeSplit(t[2].id, with: t[0].id, onLeft: true)
        #expect(store.splits == [TabSplit(left: t[2].id, right: t[0].id)])
    }

    @Test func swapResizeAndClose() {
        let (store, t) = store(3)
        store.makeSplit(t[1].id, with: t[0].id, onLeft: true)
        store.setSplitFraction(0.95, containing: t[0].id)
        #expect(store.split(containing: t[1].id)?.fraction == TabSplit.maxFraction)
        store.swapSplit(containing: t[0].id)
        let swapped = store.split(containing: t[0].id)
        #expect(swapped?.left == t[0].id)
        #expect(abs((swapped?.fraction ?? 0) - 0.2) < 0.0001)
        store.close(t[1].id)
        #expect(store.splits.isEmpty)
    }

    @Test func tabListShowsPairsAsOneEntry() {
        let ids = (0..<5).map { _ in UUID() }
        let pair = TabSplit(left: ids[3], right: ids[1])
        let elsewhere = TabSplit(left: ids[4], right: UUID()) // partner not in this list
        let entries = TabSplit.entries(for: ids, splits: [pair, elsewhere])
        #expect(entries == [.single(ids[0]), .pair(pair), .single(ids[2]), .single(ids[4])])
        #expect(TabSplit.entries(for: ids, splits: []).count == 5)
        let swapped = TabListEntry.pair(TabSplit(left: ids[1], right: ids[3]))
        #expect(swapped.id == TabListEntry.pair(pair).id)
    }

    @Test func restoreDropsBrokenSplits() {
        let (store, t) = store(3)
        let ghost = UUID()
        store.restore(tabs: t, selectedID: t[0].id, recentOrder: [],
                      splits: [TabSplit(left: t[0].id, right: t[1].id), TabSplit(left: t[1].id, right: t[2].id),
                               TabSplit(left: t[2].id, right: ghost)])
        #expect(store.splits == [TabSplit(left: t[0].id, right: t[1].id)])
    }
}
