import Foundation
import Testing
@testable import Import

@Suite("Chromium session (SNSS)")
struct ChromiumSessionTests {
    /// Two windows; window 1 has three tabs (one pinned, one navigated back), window 2 one tab.
    static func session() -> SNSSBuilder {
        var s = SNSSBuilder()
        s.setTabWindow(window: 1, tab: 10)
        s.setTabWindow(window: 1, tab: 11)
        s.setTabWindow(window: 1, tab: 12)
        s.setTabWindow(window: 2, tab: 20)
        // Indexes out of creation order: 12 is first in the strip.
        s.setTabIndex(tab: 12, index: 0)
        s.setTabIndex(tab: 10, index: 1)
        s.setTabIndex(tab: 11, index: 2)
        s.setTabIndex(tab: 20, index: 0)
        s.navigation(tab: 10, index: 0, url: "https://first.example/", title: "First")
        s.navigation(tab: 10, index: 1, url: "https://second.example/", title: "Second")
        s.setSelectedNavigation(tab: 10, index: 0)  // Went back.
        s.navigation(tab: 11, index: 0, url: "https://pinned.example/", title: "Pinned 📌")
        s.setSelectedNavigation(tab: 11, index: 0)
        s.setPinned(tab: 11, true)
        s.navigation(tab: 12, index: 0, url: "https://leader.example/", title: "Leader")
        s.setSelectedNavigation(tab: 12, index: 0)
        s.navigation(tab: 20, index: 0, url: "https://other.example/", title: "Other window")
        s.setSelectedNavigation(tab: 20, index: 0)
        s.setSelectedTab(window: 1, index: 0)
        return s
    }

    @Test func rebuildsWindowsInTabOrder() {
        let groups = ChromiumSessionReader.read(Self.session().data)
        #expect(groups.count == 2)
        #expect(groups[0].name == nil)
        #expect(groups[0].tabs.map(\.title) == ["Leader", "First", "Pinned 📌"])
        #expect(groups[0].tabs.map(\.url.host) == ["leader.example", "first.example", "pinned.example"])
        #expect(groups[0].tabs.map(\.isPinned) == [false, false, true])
        #expect(groups[1].tabs.map(\.title) == ["Other window"])
    }

    @Test func dropsClosedTabsAndWindows() {
        var s = Self.session()
        s.tabClosed(12)
        s.windowClosed(2)
        let groups = ChromiumSessionReader.read(s.data)
        #expect(groups.count == 1)
        #expect(groups[0].tabs.map(\.title) == ["First", "Pinned 📌"])
    }

    @Test func unpinning() {
        var s = Self.session()
        s.setPinned(tab: 11, false)
        #expect(ChromiumSessionReader.read(s.data)[0].tabs.allSatisfy { !$0.isPinned })
    }

    @Test func skipsBrowserPagesAndEmptyWindows() {
        var s = SNSSBuilder()
        s.setTabWindow(window: 5, tab: 50)
        s.navigation(tab: 50, index: 0, url: "chrome://newtab/", title: "New Tab")
        s.setSelectedNavigation(tab: 50, index: 0)
        s.setTabWindow(window: 6, tab: 60)  // No navigations at all.
        #expect(ChromiumSessionReader.read(s.data).isEmpty)
    }

    @Test func fallsBackWhenSelectedNavigationWasPruned() {
        var s = SNSSBuilder()
        s.setTabWindow(window: 1, tab: 1)
        s.navigation(tab: 1, index: 0, url: "https://a.example/", title: "A")
        s.navigation(tab: 1, index: 1, url: "https://b.example/", title: "B")
        s.setSelectedNavigation(tab: 1, index: 4)
        #expect(ChromiumSessionReader.read(s.data).first?.tabs.first?.title == "B")
    }

    @Test func skipsUnknownCommandsAndReadsVersion1() {
        var s = SNSSBuilder(version: 1)
        s.command(200, [1, 2, 3])
        s.command(25, [UInt8](repeating: 9, count: 20))  // SetTabGroup, ignored.
        s.setTabWindow(window: 1, tab: 1)
        s.navigation(tab: 1, index: 0, url: "https://a.example/", title: "A")
        s.setSelectedNavigation(tab: 1, index: 0)
        #expect(ChromiumSessionReader.read(s.data).first?.tabs.map(\.title) == ["A"])
    }

    @Test func survivesTruncationAtEveryByte() {
        let bytes = Self.session().bytes
        for length in 0 ... bytes.count {
            _ = ChromiumSessionReader.read(Data(bytes.prefix(length)))
        }
        // Cutting inside the last command keeps everything before it.
        let cut = ChromiumSessionReader.read(Data(bytes.dropLast(3)))
        #expect(cut.count == 2)
    }

    @Test func survivesLyingLengths() {
        var s = SNSSBuilder()
        s.setTabWindow(window: 1, tab: 1)
        // A navigation whose pickle claims a huge string.
        let lying = SNSSBuilder.le32(16) + SNSSBuilder.le32(1) + SNSSBuilder.le32(0) + SNSSBuilder.le32(0x7FFF_FFFF)
            + SNSSBuilder.le32(0)
        s.command(6, lying)
        s.command(6, [1])  // Pickle shorter than its header.
        s.ints(2, 1)       // Fixed-size command missing a field.
        s.command(12, [1]) // Pinned state missing its bool.
        #expect(ChromiumSessionReader.read(s.data).isEmpty)
    }

    @Test func rejectsOtherFiles() {
        #expect(ChromiumSessionReader.read(Data("NOPE\u{3}\0\0\0".utf8)).isEmpty)
        var s = SNSSBuilder(version: 99)
        s.setTabWindow(window: 1, tab: 1)
        #expect(ChromiumSessionReader.read(s.data).isEmpty)
    }

    @Test func picksTheNewestSessionWithTabs() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        var older = SNSSBuilder()
        older.setTabWindow(window: 1, tab: 1)
        older.navigation(tab: 1, index: 0, url: "https://older.example/", title: "Older")
        older.setSelectedNavigation(tab: 1, index: 0)
        try folder.write(older.data, to: "Default/Sessions/Session_13300000000000000")
        try folder.write(Self.session().data, to: "Default/Sessions/Session_13400000000000000")
        try folder.write(SNSSBuilder().data, to: "Default/Sessions/Session_9")
        try folder.write(Data(), to: "Default/Sessions/Tabs_13500000000000000")

        let profile = folder.url.appendingPathComponent("Default")
        #expect(ChromiumSessionReader.sessionFiles(in: profile).map(\.lastPathComponent)
            == ["Session_13400000000000000", "Session_13300000000000000", "Session_9"])
        #expect(ChromiumSessionReader.read(profile: profile).count == 2)

        // The newest file being empty (browser just started writing it) falls back to the previous one.
        try folder.write(SNSSBuilder().data, to: "Default/Sessions/Session_13900000000000000")
        #expect(ChromiumSessionReader.read(profile: profile).count == 2)
    }

    @Test func readsLegacyCurrentSession() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        try folder.write(Self.session().data, to: "Default/Current Session")
        #expect(ChromiumSessionReader.read(profile: folder.url.appendingPathComponent("Default")).count == 2)
    }

    @Test func pickleDecodesStringsAndPadding() {
        let body = SNSSBuilder.pickleString("abcde") + SNSSBuilder.pickleString16("héllo 🎉") + SNSSBuilder.le32(42)
        var pickle = PickleReader(SNSSBuilder.le32(UInt32(body.count)) + body)
        #expect(pickle?.string() == "abcde")
        #expect(pickle?.string16() == "héllo 🎉")
        #expect(pickle?.int32() == 42)
        #expect(pickle?.int32() == nil)
    }
}
