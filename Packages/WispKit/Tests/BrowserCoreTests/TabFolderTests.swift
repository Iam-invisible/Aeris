import Foundation
import Testing
@testable import BrowserCore

@Suite("Tab folders and multi-select")
@MainActor
struct TabFolderTests {
    /// A store with tabs named by letter, added in order (end placement), the first one selected.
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

    // MARK: Folder model

    @Test func createFolderGathersTabsAtTheFirstOnesPlace() {
        let (store, t) = makeStore(["a", "b", "c", "d", "e"])
        let folder = store.createFolder(named: "  Reading  ", with: ids(t, "d", "b"))
        #expect(folder.name == "Reading")
        #expect(order(store) == ["a", "b", "d", "c", "e"])
        #expect(store.tabs(inFolder: folder.id).map(\.title) == ["b", "d"])
        #expect(store.listItems(pinned: false).map(\.id) == [t["a"]!.id, folder.id, t["c"]!.id, t["e"]!.id])
    }

    @Test func folderInThePinnedSectionPinsItsTabs() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.setPinned(t["a"]!.id, true)
        let folder = store.createFolder(with: ids(t, "a", "c"))
        #expect(folder.isPinned)
        #expect(t["c"]!.isPinned)
        #expect(store.pinnedTabs.map(\.title) == ["a", "c"])
        #expect(store.regularTabs.map(\.title) == ["b"])
    }

    @Test func blankNamesAreIgnored() {
        let (store, t) = makeStore(["a"])
        let folder = store.createFolder(named: "  ", with: ids(t, "a"))
        #expect(folder.name == TabFolder.defaultName)
        store.renameFolder(folder.id, to: "Work")
        store.renameFolder(folder.id, to: "   ")
        #expect(store.folder(folder.id)?.name == "Work")
    }

    @Test func addAndRemoveTabs() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let folder = store.createFolder(with: ids(t, "b"))
        store.addToFolder(ids(t, "d", "a"), folder: folder.id)
        // Added at the end of the folder, in list order.
        #expect(order(store) == ["b", "a", "d", "c"])
        #expect(store.tabs(inFolder: folder.id).map(\.title) == ["b", "a", "d"])
        store.removeFromFolder(ids(t, "b"))
        // It leaves to just below the folder.
        #expect(order(store) == ["a", "d", "b", "c"])
        #expect(t["b"]!.folderID == nil)
    }

    @Test func addingToAnEmptyFolderPutsTabsAtTheTopOfItsSection() {
        let (store, t) = makeStore(["a", "b", "c"])
        let folder = store.createFolder(with: [])
        #expect(store.listItems(pinned: false).first?.id == folder.id)
        store.addToFolder(ids(t, "c"), folder: folder.id)
        #expect(order(store) == ["c", "a", "b"])
    }

    @Test func collapsingHidesTabsExceptTheOneInFront() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let folder = store.createFolder(with: ids(t, "b", "c"))
        store.select(t["c"]!.id)
        store.setFolderCollapsed(folder.id, true)
        #expect(store.visibleOrder == ids(t, "a", "c", "d"))
        #expect(!store.isShownInList(t["b"]!))
    }

    @Test func deleteFolderKeepsTabsInPlace() {
        let (store, t) = makeStore(["a", "b", "c"])
        let folder = store.createFolder(with: ids(t, "b", "c"))
        let members = store.deleteFolder(folder.id)
        #expect(members == ids(t, "b", "c"))
        #expect(store.folders.isEmpty)
        #expect(order(store) == ["a", "b", "c"])
        #expect(store.tabs.allSatisfy { $0.folderID == nil })
    }

    @Test func pinningAFolderMovesItsTabs() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.setPinned(t["a"]!.id, true)
        let folder = store.createFolder(with: ids(t, "b", "c"))
        store.setFolderPinned(folder.id, true)
        #expect(store.pinnedTabs.map(\.title) == ["a", "b", "c"])
        store.setFolderPinned(folder.id, false)
        #expect(store.pinnedTabs.map(\.title) == ["a"])
        #expect(store.regularTabs.map(\.title) == ["b", "c"])
    }

    @Test func pinningOneTabTakesItOutOfItsFolder() {
        let (store, t) = makeStore(["a", "b", "c"])
        let folder = store.createFolder(with: ids(t, "b", "c"))
        store.setPinned(t["c"]!.id, true)
        #expect(t["c"]!.folderID == nil)
        #expect(store.tabs(inFolder: folder.id).map(\.title) == ["b"])
    }

    @Test func draggingOntoAFolderTabJoinsTheFolder() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let folder = store.createFolder(with: ids(t, "b", "c"))
        store.move(t["d"]!.id, to: t["b"]!.id)
        #expect(order(store) == ["a", "d", "b", "c"])
        #expect(t["d"]!.folderID == folder.id)
        // And onto a loose tab leaves it.
        store.move(t["d"]!.id, to: t["a"]!.id)
        #expect(t["d"]!.folderID == nil)
        #expect(order(store) == ["d", "a", "b", "c"])
    }

    @Test func movingAFolderMovesItsTabsTogether() {
        let (store, t) = makeStore(["a", "b", "c", "d", "e"])
        let folder = store.createFolder(with: ids(t, "a", "b"))
        store.moveFolder(folder.id, to: t["d"]!.id)
        #expect(order(store) == ["c", "d", "a", "b", "e"])
        store.moveFolder(folder.id, to: t["c"]!.id)
        #expect(order(store) == ["a", "b", "c", "d", "e"])
        // A tab in another folder stands for that folder: no nesting.
        let other = store.createFolder(with: ids(t, "d", "e"))
        store.moveFolder(folder.id, to: t["e"]!.id)
        #expect(order(store) == ["c", "d", "e", "a", "b"])
        #expect(t["a"]!.folderID == folder.id)
        store.moveFolder(folder.id, toFolder: other.id)
        #expect(order(store) == ["c", "a", "b", "d", "e"])
    }

    @Test func goneFoldersAreForgotten() {
        let (store, t) = makeStore(["a", "b"])
        let lost = BrowserTab(url: URL(string: "https://x.com"), title: "x")
        lost.folderID = UUID()
        store.restore(tabs: [t["a"]!, lost, t["b"]!], selectedID: nil, recentOrder: [])
        #expect(lost.folderID == nil)
    }

    @Test func itemsJoinSplitPairsInsideAndOutsideFolders() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let folder = store.createFolder(with: ids(t, "c", "d"))
        store.makeSplit(t["d"]!.id, with: t["c"]!.id, onLeft: false)
        store.makeSplit(t["b"]!.id, with: t["a"]!.id, onLeft: false)
        let items = store.listItems(pinned: false)
        #expect(items.count == 2)
        guard case .entry(.pair) = items[0], case .folder(let shown, let children) = items[1] else {
            Issue.record("unexpected items \(items)")
            return
        }
        #expect(shown.id == folder.id)
        #expect(children.count == 1)
    }

    @Test func splittingWithAFolderTabJoinsTheFolder() {
        let (store, t) = makeStore(["a", "b", "c"])
        let folder = store.createFolder(with: ids(t, "b"))
        store.makeSplit(t["c"]!.id, with: t["b"]!.id, onLeft: false)
        #expect(t["c"]!.folderID == folder.id)
    }

    @Test func reopenedTabsRememberTheirFolder() {
        let (store, t) = makeStore(["a", "b"])
        let folder = store.createFolder(with: ids(t, "b"))
        store.close(t["b"]!.id)
        #expect(store.popClosed()?.folderID == folder.id)
    }

    // MARK: Selection ranges

    @Test func commandClickStartsWithTheTabInFront() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.toggleMultiSelect(t["c"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "a", "c"))
        store.toggleMultiSelect(t["a"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "c"))
    }

    @Test func shiftClickSelectsARangeFromTheAnchor() {
        let (store, t) = makeStore(["a", "b", "c", "d", "e"])
        store.toggleMultiSelect(t["b"]!.id) // picks a (in front) and b; b is the anchor
        store.extendMultiSelect(to: t["d"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "b", "c", "d"))
        // Back up past the anchor: the range flips, the anchor stays.
        store.extendMultiSelect(to: t["a"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "a", "b"))
    }

    @Test func shiftClickWithNothingPickedStartsAtTheTabInFront() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.select(t["b"]!.id)
        store.extendMultiSelect(to: t["c"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "b", "c"))
    }

    @Test func rangesSkipTabsInCollapsedFolders() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        let folder = store.createFolder(with: ids(t, "b", "c"))
        store.setFolderCollapsed(folder.id, true)
        store.extendMultiSelect(to: t["d"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "a", "d"))
    }

    @Test func actionTargetsAreThePickedTabsOnlyWhenTheClickedOneIsAmongThem() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.toggleMultiSelect(t["c"]!.id)
        #expect(store.actionTargets(for: t["c"]!.id) == ids(t, "a", "c"))
        #expect(store.actionTargets(for: t["b"]!.id) == ids(t, "b"))
    }

    @Test func closingForgetsPickedTabs() {
        let (store, t) = makeStore(["a", "b", "c"])
        store.toggleMultiSelect(t["b"]!.id)
        store.close(t["b"]!.id)
        #expect(store.multiSelectedIDs == ids(t, "a"))
    }

    @Test func selectionValueClearsAndRetains() {
        var selection = TabMultiSelection()
        let a = UUID(), b = UUID()
        selection.toggle(a, current: nil)
        selection.toggle(b, current: nil)
        selection.retain([b])
        #expect(selection.ids == [b])
        #expect(selection.anchor == b)
        selection.clear()
        #expect(selection.isEmpty && selection.anchor == nil)
    }

    // MARK: Moving several tabs

    @Test func movingSeveralTabsKeepsTheirOrder() {
        let (store, t) = makeStore(["a", "b", "c", "d", "e"])
        store.move(ids(t, "d", "a"), to: t["c"]!.id) // first of them (a) is above c: they land after it
        #expect(order(store) == ["b", "c", "a", "d", "e"])
        store.move(ids(t, "e", "c"), to: t["b"]!.id) // first (c) is below b: before it
        #expect(order(store) == ["c", "e", "b", "a", "d"])
    }

    @Test func movingSeveralTabsAdoptsTheTargetsSection() {
        let (store, t) = makeStore(["a", "b", "c", "d"])
        store.setPinned(t["a"]!.id, true)
        store.move(ids(t, "c", "d"), to: t["a"]!.id)
        #expect(store.pinnedTabs.map(\.title) == ["c", "d", "a"])
        store.moveToSection(ids(t, "c", "a"), pinned: false)
        #expect(store.pinnedTabs.map(\.title) == ["d"])
        #expect(store.regularTabs.map(\.title) == ["c", "a", "b"])
    }

    @Test func movingATabOntoItselfDoesNothing() {
        let (store, t) = makeStore(["a", "b"])
        store.move(ids(t, "a", "b"), to: t["b"]!.id)
        #expect(order(store) == ["a", "b"])
    }

    // MARK: Session

    @Test func folderSessionsRoundTrip() throws {
        let folder = TabFolder(name: "Trip", isPinned: true, isCollapsed: true)
        let tab = TabSnapshot(id: UUID(), url: URL(string: "https://a.com"), title: "a", isPinned: true,
                              interactionState: nil, folderID: folder.id)
        let part = SpaceTabsSnapshot(spaceID: Space.home.id, tabs: [tab], selectedTabID: tab.id,
                                     recentOrder: [tab.id], folders: [folder])
        let session = SessionSnapshot(windows: [WindowSnapshot(id: UUID(), tabs: [], selectedTabID: nil, recentOrder: [],
                                                               frame: nil, isSidebarVisible: true, spaces: [part])])
        let decoded = try JSONDecoder().decode(SessionSnapshot.self, from: JSONEncoder().encode(session))
        #expect(decoded == session)
        #expect(decoded.windows[0].spaces?[0].folders == [folder])
    }

    @Test func oldSessionsStillDecode() throws {
        let id = UUID()
        let json = """
        {"version":2,"windows":[{"id":"\(UUID().uuidString)","tabs":[],"recentOrder":[],
         "spaces":[{"spaceID":"\(Space.home.id.uuidString)","recentOrder":[],"selectedTabID":"\(id.uuidString)",
           "tabs":[{"id":"\(id.uuidString)","url":"https://a.com","title":"a","isPinned":false}]}]}]}
        """
        let decoded = try JSONDecoder().decode(SessionSnapshot.self, from: Data(json.utf8))
        let part = try #require(decoded.windows.first?.spaces?.first)
        #expect(part.folders == nil)
        #expect(part.tabs.first?.folderID == nil)
    }

    @Test func foldersFromADeletedSpaceMoveToTheFirstOne() {
        let gone = UUID()
        let folder = TabFolder(name: "Kept")
        let tab = TabSnapshot(id: UUID(), url: nil, title: "a", isPinned: false, interactionState: nil, folderID: folder.id)
        let window = WindowSnapshot(id: UUID(), tabs: [], selectedTabID: nil, recentOrder: [], frame: nil,
                                    isSidebarVisible: true,
                                    spaces: [SpaceTabsSnapshot(spaceID: gone, tabs: [tab], selectedTabID: nil,
                                                               recentOrder: [], folders: [folder])])
        let parts = window.tabsBySpace(existing: [.home])
        #expect(parts.first?.spaceID == Space.home.id)
        #expect(parts.first?.folders == [folder])
    }
}
