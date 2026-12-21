import Foundation
import Testing
@testable import BrowserCore

@Suite("Tidy tabs into folders")
@MainActor
struct TabTidyFolderTests {
    private func makeStore(_ names: [String]) -> (TabStore, [String: BrowserTab]) {
        let store = TabStore()
        var byName: [String: BrowserTab] = [:]
        for name in names {
            let tab = BrowserTab(url: URL(string: "https://\(name).com"), title: name)
            store.add(tab, placement: .end, select: false)
            byName[name] = tab
        }
        if let first = names.first { store.select(byName[first]!.id) }
        return (store, byName)
    }

    private func order(_ store: TabStore) -> [String] { store.orderedTabs.map(\.title) }
    private func ids(_ tabs: [String: BrowserTab], _ names: String...) -> [UUID] { names.map { tabs[$0]!.id } }
    private func names(_ store: TabStore, _ folder: UUID) -> [String] { store.tabs(inFolder: folder).map(\.title) }

    @Test func eachGroupBecomesANamedFolderAboveTheLooseTabs() {
        let (store, t) = makeStore(["a", "b", "c", "d", "e", "f"])
        let filled = store.sortIntoFolders([
            TidyGroup(name: "Work", tabIDs: ids(t, "c", "a")),
            TidyGroup(name: "Shopping", tabIDs: ids(t, "e", "b")),
            TidyGroup(name: TidyPlan.otherGroupName, tabIDs: ids(t, "f", "d")),
        ], collapse: false)
        #expect(filled.count == 2)
        #expect(store.folders.map(\.name) == ["Work", "Shopping"])
        #expect(names(store, filled[0]) == ["c", "a"])
        #expect(names(store, filled[1]) == ["e", "b"])
        #expect(order(store) == ["c", "a", "e", "b", "f", "d"])
        #expect(store.tab(t["f"]!.id)?.folderID == nil)
        #expect(store.folders.allSatisfy { !$0.isPinned && !$0.isCollapsed })
    }

    @Test func oneTabGroupsStayLoose() {
        let (store, t) = makeStore(["a", "b", "c"])
        let filled = store.sortIntoFolders([
            TidyGroup(name: "News", tabIDs: ids(t, "a", "b")),
            TidyGroup(name: "Recipes", tabIDs: ids(t, "c")),
        ], collapse: false)
        #expect(filled.count == 1)
        #expect(store.folders.map(\.name) == ["News"])
        #expect(store.tab(t["c"]!.id)?.folderID == nil)
        #expect(order(store) == ["a", "b", "c"])
    }

    @Test func nothingChangesWithoutAGroupWorthAFolder() {
        let (store, t) = makeStore(["a", "b", "c"])
        let filled = store.sortIntoFolders([TidyGroup(name: "Other", tabIDs: ids(t, "c", "b", "a"))])
        #expect(filled.isEmpty)
        #expect(store.folders.isEmpty)
        #expect(order(store) == ["a", "b", "c"])
    }

    @Test func yourFoldersAndPinnedTabsAreLeftAlone() {
        let (store, t) = makeStore(["p", "a", "b", "c", "d", "e"])
        store.setPinned(t["p"]!.id, true)
        let mine = store.createFolder(named: "Mine", with: ids(t, "a", "b"))
        // The plan names tabs that aren't loose (pinned "p", "a" in my folder); they're ignored.
        let filled = store.sortIntoFolders([
            TidyGroup(name: "Travel", tabIDs: ids(t, "p", "a", "e", "c")),
        ], collapse: false)
        #expect(names(store, mine.id) == ["a", "b"])
        #expect(names(store, filled[0]) == ["e", "c"])
        #expect(store.tab(t["p"]!.id)?.isPinned == true)
        // New folders first, then yours, then what's left loose.
        #expect(order(store) == ["p", "e", "c", "a", "b", "d"])
    }

    @Test func aGroupNamedLikeYourFolderJoinsIt() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let mine = store.createFolder(named: "Reading", with: ids(t, "a"))
        let filled = store.sortIntoFolders([TidyGroup(name: "reading", tabIDs: ids(t, "d", "c"))], collapse: false)
        #expect(filled == [mine.id])
        #expect(store.folders.count == 1)
        #expect(names(store, mine.id) == ["a", "d", "c"])
        #expect(order(store) == ["a", "d", "c", "b"])
    }

    @Test func splitTabsStayTogether() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        store.makeSplit(t["b"]!.id, with: t["d"]!.id, onLeft: false)
        let filled = store.sortIntoFolders([
            TidyGroup(name: "Code", tabIDs: ids(t, "a", "b")),
            TidyGroup(name: "Docs", tabIDs: ids(t, "c", "d")),
        ], collapse: false)
        #expect(store.tab(t["d"]!.id)?.folderID == filled[0])
        #expect(store.split(containing: t["b"]!.id) != nil)
        // "Docs" kept only "c", so it stayed loose.
        #expect(filled.count == 1)
        #expect(store.tab(t["c"]!.id)?.folderID == nil)
    }

    @Test func foldersCloseExceptTheOneWithTheTabInFront() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let filled = store.sortIntoFolders([
            TidyGroup(name: "One", tabIDs: ids(t, "a", "b")),
            TidyGroup(name: "Two", tabIDs: ids(t, "c", "d")),
        ])
        #expect(store.folder(filled[0])?.isCollapsed == false)
        #expect(store.folder(filled[1])?.isCollapsed == true)
    }
}
