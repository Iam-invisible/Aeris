import Foundation
import Testing
@testable import BrowserCore

private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
private let window = UUID(), space = Space.home

private func tab(_ address: String, id: UUID = UUID(), state: Data? = nil) -> TabSnapshot {
    TabSnapshot(id: id, url: URL(string: address), title: address, isPinned: false, interactionState: state)
}

private func moment(_ tabs: [TabSnapshot], at seconds: TimeInterval) -> RewindMoment {
    let part = SpaceTabsSnapshot(spaceID: space.id, tabs: tabs, selectedTabID: tabs.first?.id, recentOrder: tabs.map(\.id))
    return RewindMoment(date: start.addingTimeInterval(seconds),
                        windows: [WindowSnapshot(id: window, tabs: [], selectedTabID: nil, recentOrder: [], frame: nil,
                                                 isSidebarVisible: true, spaces: [part], currentSpaceID: space.id)],
                        spaces: [space])
}

/// A page state like WebKit's: a 4-byte header and a property list of visited pages.
private func state(_ pages: [(url: String, data: String)], current: Int) -> Data {
    let entries = pages.map { ["SessionHistoryEntryURL": $0.url, "SessionHistoryEntryData": Data($0.data.utf8)] as [String: Any] }
    let root: [String: Any] = ["SessionHistory": ["SessionHistoryEntries": entries, "SessionHistoryCurrentIndex": current] as [String: Any]]
    return Data([0, 0, 0, 2]) + (try! PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0))
}

@Suite struct RewindRecorderTests {
    private let a = tab("https://a.com"), b = tab("https://b.com"), c = tab("https://c.com")

    @Test func keepsAtMostOneMomentAMinute() {
        var recorder = RewindRecorder()
        #expect(recorder.sessionChanged(to: moment([a], at: 0)).count == 1)
        #expect(recorder.sessionChanged(to: moment([a, b], at: 20)).isEmpty)
        #expect(recorder.sessionChanged(to: moment([a, b, c], at: 61)).map(\.tabs.count) == [3])
        // The same tabs again (a scroll, a tab switch) wait ten minutes.
        #expect(recorder.sessionChanged(to: moment([a, b, c], at: 300)).isEmpty)
        #expect(recorder.sessionChanged(to: moment([a, b, c], at: 700)).count == 1)
    }

    @Test func closingEverythingKeepsWhatWasThereJustBefore() {
        var recorder = RewindRecorder()
        _ = recorder.sessionChanged(to: moment([a], at: 0))
        _ = recorder.sessionChanged(to: moment([a, b, c], at: 30))
        #expect(recorder.sessionChanged(to: moment([a], at: 40)).map(\.tabs.count) == [3])
        // Those tabs are safe now, so closing more doesn't add to the timeline.
        #expect(recorder.sessionChanged(to: moment([], at: 42)).isEmpty)
    }

    @Test func aChangeThatHadToWaitIsKeptWhenTheNextOneComes() {
        var recorder = RewindRecorder()
        _ = recorder.sessionChanged(to: moment([a], at: 0))
        let other = tab("https://elsewhere.com", id: a.id)
        _ = recorder.sessionChanged(to: moment([other], at: 30))
        let kept = recorder.sessionChanged(to: moment([tab("https://third.com", id: a.id)], at: 500))
        #expect(kept.map { $0.tabs[0].title } == ["https://elsewhere.com", "https://third.com"])
    }

    @Test func quittingKeepsWhatIsWaitingOnce() {
        var recorder = RewindRecorder()
        _ = recorder.sessionChanged(to: moment([a], at: 0))
        _ = recorder.sessionChanged(to: moment([a, b], at: 10))
        #expect(recorder.flush()?.tabs.count == 2)
        #expect(recorder.flush() == nil)
        _ = recorder.sessionChanged(to: moment([a, b, c], at: 20))
        recorder.forget()
        #expect(recorder.flush() == nil)
    }
}

@Suite struct RewindPolicyTests {
    @Test func oldMomentsThinOutAndTheFullestStays() {
        let now = start
        func mark(_ id: Int64, hoursAgo: Double, tabs: Int = 3) -> RewindMark {
            RewindMark(id: id, date: now.addingTimeInterval(-hoursAgo * 3600), tabCount: tabs)
        }
        // Buckets are by the clock, so line the old ones up on one.
        let hour = (now.timeIntervalSinceReferenceDate / 3600).rounded(.down) * 3600
        func old(_ id: Int64, days: Double, minutes: Double, tabs: Int) -> RewindMark {
            RewindMark(id: id, date: Date(timeIntervalSinceReferenceDate: hour - days * 86_400 + minutes * 60), tabCount: tabs)
        }
        let marks = [old(1, days: 40, minutes: 0, tabs: 9),
                     old(2, days: 10, minutes: 1, tabs: 2), old(3, days: 10, minutes: 20, tabs: 12), old(4, days: 10, minutes: 50, tabs: 1),
                     old(5, days: 3, minutes: 1, tabs: 4), old(6, days: 3, minutes: 5, tabs: 4), old(7, days: 3, minutes: 20, tabs: 1),
                     mark(8, hoursAgo: 2), mark(9, hoursAgo: 2), mark(10, hoursAgo: 0)]
        #expect(Set(RewindPolicy.toDrop(marks, now: now, keep: .month)) == [1, 2, 4, 5])
        #expect(Set(RewindPolicy.toDrop(marks, now: now, keep: .day)) == [1, 2, 3, 4, 5, 6, 7])
        #expect(RewindPolicy.toDrop([marks[0]], now: now, keep: .day).isEmpty) // the newest always stays
    }
}

@Suite struct RewindMomentTests {
    @Test func windowsComeBackWhereTheyWere() {
        let one = UUID(), two = UUID(), three = UUID()
        #expect(RewindWindowPlan(then: [one, two], open: [three, two]) == .init(then: [one, two], open: [three, two]))
        #expect(RewindWindowPlan(then: [one, two], open: [three, two]).targets == [three, two])
        #expect(RewindWindowPlan(then: [one, two], open: [three]).targets == [three, nil])
        let fewer = RewindWindowPlan(then: [one], open: [three, one, two])
        #expect(fewer.targets == [one] && fewer.closing == [three, two])
    }

    @Test func renamingTabsKeepsSelectionOrderAndSplits() {
        let left = tab("https://a.com"), right = tab("https://b.com")
        var snapshot = moment([left, right], at: 0).windows[0]
        snapshot.spaces![0].splits = [TabSplit(left: left.id, right: right.id, fraction: 0.4)]
        snapshot.spaces![0].tabs[0].lastActivated = start
        let part = snapshot.renamingTabs { _ in UUID() }.spaces![0]
        #expect(part.tabs[0].id != left.id)
        #expect(part.selectedTabID == part.tabs[0].id && part.recentOrder == part.tabs.map(\.id))
        #expect(part.splits?.first?.left == part.tabs[0].id && part.splits?.first?.right == part.tabs[1].id)
        #expect(part.tabs[0].lastActivated == nil) // or auto-archive would put it away again
    }

    @Test func aDeletedSpaceIsOnlyMissedWhenItHadTabs() {
        let gone = Space(name: "Bio"), empty = Space(name: "Empty")
        var then = moment([tab("https://a.com")], at: 0)
        then.spaces += [gone, empty]
        then.windows[0].spaces!.append(SpaceTabsSnapshot(spaceID: gone.id, tabs: [tab("https://b.com")], selectedTabID: nil, recentOrder: []))
        #expect(then.missingSpaces(existing: [space]).map(\.id) == [gone.id])
        #expect(then.groups.map(\.space.name) == ["Home", "Bio"])
    }
}

@Suite struct SavedPageStateTests {
    @Test func sentFormsAreTakenOut() throws {
        let form = "application/x-www-form-urlencoded user=u1&pw=hunter2"
        let dirty = state([("https://a.com/start", "ok"), ("https://a.com/session", form), ("https://a.com/page", "ok")], current: 2)
        let clean = try #require(SavedPageState.cleaned(dirty))
        #expect(clean.range(of: Data("hunter2".utf8)) == nil)
        #expect(clean.range(of: Data("https://a.com/start".utf8)) != nil && clean.range(of: Data("https://a.com/page".utf8)) != nil)
        let root = try PropertyListSerialization.propertyList(from: Data(clean.dropFirst(4)), format: nil) as! [String: [String: Any]]
        #expect(root["SessionHistory"]?["SessionHistoryCurrentIndex"] as? Int == 1)
    }

    @Test func theSessionFileHasNoFormsButKeepsOtherPages() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("session-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let form = "application/x-www-form-urlencoded pw=hunter2"
        let bank = ("https://www.chase.com/accounts", "ok")
        let sent = state([bank, ("https://a.com/session", form), ("https://a.com/page", "ok")], current: 2)
        let onForm = state([("https://a.com/session", form)], current: 0)
        let plain = state([bank], current: 0)
        let unknown = Data("something new from WebKit".utf8)
        let tabs = [sent, onForm, plain, unknown, unknown + Data(form.utf8)].map { tab("https://a.com/page", state: $0) }
        let file = SessionFile(url: url)
        try file.save(SessionSnapshot(windows: moment(tabs, at: 0).windows))
        let states = try #require(file.load()).windows[0].spaces![0].tabs.map(\.interactionState)
        #expect(states.allSatisfy { $0?.range(of: Data("hunter2".utf8)) == nil })
        #expect(states[0]?.range(of: Data("chase.com".utf8)) != nil)
        #expect(states[1] == nil && states[2] == plain && states[3] == unknown && states[4] == nil)
    }

    @Test func cleaningABigSessionIsQuick() {
        let page = state((0..<30).map { ("https://a.com/\($0)", String(repeating: "x", count: 2000)) }, current: 29)
        let time = ContinuousClock().measure { for _ in 0..<100 { _ = SavedPageState.withoutSentForms(page) } }
        print("Session: 100 tabs of \(page.count / 1024) KB looked through in \(time)")
        #expect(time < .seconds(1))
    }

    @Test func sensitivePagesAndUnknownFormatsAreNotKept() {
        #expect(SavedPageState.cleaned(state([("https://www.chase.com/accounts", "ok")], current: 0)) == nil)
        #expect(SavedPageState.cleaned(state([("https://a.com/login", "ok"), ("https://a.com/x", "ok")], current: 1))?
            .range(of: Data("a.com/login".utf8)) == nil)
        #expect(SavedPageState.cleaned(Data("something new from WebKit".utf8)) == nil)
        let plain = state([("http://localhost:3000/", "ok")], current: 0)
        #expect(SavedPageState.cleaned(plain) == plain)
    }
}

@Suite struct RewindDatabaseTests {
    private func page(_ name: String) -> Data { state([("https://\(name).com/", name)], current: 0) }

    @Test func momentsComeBackWithTheirStates() async throws {
        let database = try RewindDatabase(url: nil)
        let a = page("a"), b = page("b")
        let shared = tab("https://a.com/", state: a)
        let first = try await database.add(moment([shared], at: 0))
        let second = try await database.add(moment([shared, tab("https://b.com/", state: b)], at: 100))
        #expect(try await database.marks().map(\.tabCount) == [1, 2])
        #expect(try await database.moment(second)?.tabs.allSatisfy { $0.interactionState == nil } == true)
        #expect(try await database.moment(second, withStates: true)?.tabs.map(\.interactionState) == [a, b])
        #expect(try await database.moment(first, withStates: true)?.tabs[0].interactionState == a)
        #expect(try await database.moment(99) == nil)
    }

    @Test func clearingHistoryForgetsWhatItCovers() async throws {
        let database = try RewindDatabase(url: nil)
        _ = try await database.add(moment([tab("https://a.com/")], at: 0))
        _ = try await database.add(moment([tab("https://b.com/")], at: 100))
        try await database.forget(since: start.addingTimeInterval(50))
        #expect(try await database.marks().count == 1)
        try await database.removeAll()
        #expect(try await database.marks().isEmpty)
    }

    @Test func deletedPagesLeaveNoTraceInTheFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("rewind-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Rewind.sqlite")
        let database = try RewindDatabase(url: url)
        let through = state([("https://video.tiktok.com/1", "x"), ("https://b.com/", "b")], current: 1)
        _ = try await database.add(moment([tab("https://video.tiktok.com/2"), tab("https://b.com/", state: through),
                                           tab("https://c.com/", state: page("c"))], at: 0))
        _ = try await database.add(moment([tab("https://www.tiktok.com/")], at: 100))
        try await database.forget(sites: ["tiktok.com"])
        let left = try #require(try await database.marks().first)
        #expect(try await database.marks().count == 1)
        let tabs = try #require(try await database.moment(left.id, withStates: true)).tabs
        #expect(tabs.map(\.url?.absoluteString) == ["https://b.com/", "https://c.com/"])
        #expect(tabs[0].interactionState == nil && tabs[1].interactionState != nil)
        try await database.forget(addresses: ["https://c.com/"])
        #expect(try await database.moment(left.id)?.tabs.count == 1)
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
    }

    @Test func aMonthOfHeavyUseStaysSmallAndQuick() async throws {
        let database = try RewindDatabase(url: nil)
        let tabs = (0..<50).map { tab("https://site\($0).com/page", state: state([("https://site\($0).com/page", String(repeating: "\($0)", count: 400))], current: 0)) }
        let clock = ContinuousClock()
        let adding = try await clock.measure {
            for minute in 0..<400 { _ = try await database.add(moment(tabs, at: Double(minute) * 120)) }
        }
        let size = try await database.size()
        let id = try #require(try await database.marks().last?.id)
        let opening = try await clock.measure { _ = try await database.moment(id) }
        print("Rewind: 400 moments of 50 tabs added in \(adding), \(size / 1024) KB, one opened in \(opening)")
        #expect(size < 10 * 1_048_576)
        try await database.thin(now: start.addingTimeInterval(400 * 120), keep: .month, sizeLimit: size / 2)
        #expect(try await database.size() <= size / 2)
        #expect(try await !database.marks().isEmpty)
    }
}
