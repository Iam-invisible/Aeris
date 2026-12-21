import Foundation
import Testing
@testable import BrowserCore

@Suite("Spaces")
struct SpaceTests {
    let work = Space(name: "Work", icon: "briefcase.fill", color: .ocean)
    let play = Space(name: "Play", icon: "gamecontroller.fill", color: .mint, isolatesData: true)

    @Test func sageIsTheDefaultButSavedColorsStay() throws {
        #expect(Space.home.color == .sage)
        #expect(Space(name: "New").color == .sage)
        #expect(SpaceColor.sage.displayName == "Sage")
        // A Space saved without a color (an old file) keeps the old black and white, so nobody's look changes.
        let old = try JSONDecoder().decode(Space.self, from: Data(#"{"id":"5A1E0000-0000-4000-8000-000000000009","name":"Old","icon":"wisp.spark"}"#.utf8))
        #expect(old.color == .breeze)
        let saved = try JSONDecoder().decode(Space.self, from: JSONEncoder().encode(Space(name: "Kept", color: .breeze)))
        #expect(saved.color == .breeze)
    }

    @Test func settingsAlwaysHaveASpace() throws {
        #expect(BrowserSettings().spaces == [.home])
        // Settings saved before Spaces existed get Home.
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"layout":"compactTop"}"#.utf8))
        #expect(old.spaces == [.home])
        #expect(old.layout == .compactTop)
        // An empty or duplicated list is repaired.
        var settings = BrowserSettings()
        settings.spaces = []
        #expect(settings.spaces == [.home])
        settings.spaces = [work, work, play]
        #expect(settings.spaces.map(\.id) == [work.id, play.id])
        // And Spaces survive a round trip.
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: data).spaces == [work, play])
    }

    @Test func neighborsWrapAround() {
        let spaces = [Space.home, work, play]
        #expect(SpaceList.neighbor(of: Space.home.id, offset: 1, in: spaces) == work)
        #expect(SpaceList.neighbor(of: play.id, offset: 1, in: spaces) == .home)
        #expect(SpaceList.neighbor(of: Space.home.id, offset: -1, in: spaces) == play)
        #expect(SpaceList.neighbor(of: UUID(), offset: 1, in: spaces) == work)
        #expect(SpaceList.neighbor(of: work.id, offset: 1, in: []) == nil)
    }

    @Test func deletingFallsBackToTheSpaceBefore() {
        let spaces = [Space.home, work, play]
        #expect(SpaceList.fallback(afterRemoving: play.id, from: spaces) == work)
        #expect(SpaceList.fallback(afterRemoving: Space.home.id, from: spaces) == work)
        #expect(SpaceList.fallback(afterRemoving: work.id, from: [work]) == nil)
    }

    @Test func moving() {
        let spaces = [Space.home, work, play]
        #expect(SpaceList.moving(play.id, to: 0, in: spaces).map(\.name) == ["Play", "Home", "Work"])
        #expect(SpaceList.moving(Space.home.id, to: 9, in: spaces).map(\.name) == ["Work", "Play", "Home"])
    }

    @Test func suggestionsAvoidTakenNamesAndColors() {
        #expect(Space.suggestedName(existing: [.home]) == "Space 2")
        #expect(Space.suggestedName(existing: [.home, Space(name: "space 3")]) == "Space 4")
        #expect(Space.suggestedColor(existing: [.home]) == .breeze) // Home is Sage, so the next new Space offers black and white
        #expect(Space.suggestedColor(existing: SpaceColor.allCases.map { Space(name: "x", color: $0) }) == .breeze)
        #expect(Set(Space.iconChoices).count == Space.iconChoices.count)
        #expect(Space.iconName("briefcase.fill") == "Briefcase")
        #expect(Space.iconName("wisp.compass") == "Compass")
        #expect(Space.iconChoices.allSatisfy { $0.hasPrefix("wisp.") })
        #expect(Space.iconName("cup.and.saucer.fill") == "Cup and saucer")
    }
}

@Suite("Sessions with Spaces")
struct SpaceSessionTests {
    func tab(_ title: String) -> TabSnapshot {
        TabSnapshot(id: UUID(), url: URL(string: "https://\(title).test"), title: title, isPinned: false,
                    interactionState: nil)
    }

    @Test func oldSessionsGoToTheFirstSpace() throws {
        // A window saved before Spaces: no `spaces` key at all.
        let a = tab("a"), b = tab("b")
        let old = WindowSnapshot(id: UUID(), tabs: [a, b], selectedTabID: b.id, recentOrder: [b.id, a.id],
                                 frame: nil, isSidebarVisible: true)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as! [String: Any]
        json.removeValue(forKey: "spaces")
        let decoded = try JSONDecoder().decode(WindowSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        let home = Space.home
        let parts = decoded.tabsBySpace(existing: [home, Space(name: "Work")])
        #expect(parts.count == 1)
        #expect(parts[0].spaceID == home.id)
        #expect(parts[0].tabs.map(\.title) == ["a", "b"])
        #expect(parts[0].selectedTabID == b.id)
    }

    @Test func tabsOfDeletedSpacesMoveToTheFirstOne() {
        let work = Space(name: "Work")
        let gone = UUID()
        let a = tab("a"), b = tab("b"), c = tab("c")
        let snapshot = WindowSnapshot(
            id: UUID(), tabs: [], selectedTabID: nil, recentOrder: [], frame: nil, isSidebarVisible: nil,
            spaces: [
                SpaceTabsSnapshot(spaceID: work.id, tabs: [a], selectedTabID: a.id, recentOrder: [a.id]),
                SpaceTabsSnapshot(spaceID: Space.home.id, tabs: [b], selectedTabID: b.id, recentOrder: [b.id]),
                SpaceTabsSnapshot(spaceID: gone, tabs: [c], selectedTabID: c.id, recentOrder: [c.id]),
                SpaceTabsSnapshot(spaceID: work.id, tabs: [], selectedTabID: nil, recentOrder: []),
            ],
            currentSpaceID: work.id)
        let parts = snapshot.tabsBySpace(existing: [.home, work])
        #expect(parts.map(\.spaceID) == [work.id, Space.home.id])
        #expect(parts[1].tabs.map(\.title) == ["b", "c"])
        #expect(parts[1].selectedTabID == b.id)
        #expect(parts[1].recentOrder == [b.id, c.id])
    }
}

@Suite("Space swipe")
struct SpaceSwipeTests {
    @Test func sidewaysSwipeSwitchesOnce() {
        var tracker = SpaceSwipeTracker()
        #expect(tracker.handle(.began, fingerDX: 0, fingerDY: 0) == .init(consume: false, offset: nil))
        #expect(tracker.handle(.changed, fingerDX: -10, fingerDY: 1).consume)
        #expect(tracker.handle(.changed, fingerDX: -20, fingerDY: 0).offset == nil)
        #expect(tracker.handle(.changed, fingerDX: -15, fingerDY: 0) == .init(consume: true, offset: 1))
        // Further travel in the same gesture doesn't switch again.
        #expect(tracker.handle(.changed, fingerDX: -80, fingerDY: 0) == .init(consume: true, offset: nil))
        #expect(tracker.handle(.ended, fingerDX: 0, fingerDY: 0) == .init(consume: true, offset: nil))
        // A new gesture to the right goes back.
        _ = tracker.handle(.began, fingerDX: 0, fingerDY: 0)
        #expect(tracker.handle(.changed, fingerDX: 45, fingerDY: 2).offset == -1)
    }

    @Test func verticalScrollingIsLeftAlone() {
        var tracker = SpaceSwipeTracker()
        _ = tracker.handle(.began, fingerDX: 0, fingerDY: 0)
        #expect(tracker.handle(.changed, fingerDX: 2, fingerDY: 12) == .init(consume: false, offset: nil))
        // Drifting sideways later in a vertical scroll still doesn't switch.
        #expect(tracker.handle(.changed, fingerDX: -90, fingerDY: 0) == .init(consume: false, offset: nil))
        #expect(tracker.handle(.ended, fingerDX: 0, fingerDY: 0).consume == false)
    }

    @Test func tinyMovementsDecideNothing() {
        var tracker = SpaceSwipeTracker()
        _ = tracker.handle(.began, fingerDX: 0, fingerDY: 0)
        #expect(tracker.handle(.changed, fingerDX: -2, fingerDY: 1) == .init(consume: false, offset: nil))
        #expect(tracker.handle(.changed, fingerDX: -40, fingerDY: 1).offset == 1)
    }
}

@Suite("Moving tabs between Spaces")
@MainActor
struct SpaceTabMoveTests {
    @Test func closingWithoutRememberingSkipsReopen() {
        let store = TabStore()
        let a = BrowserTab(url: URL(string: "https://a.test"))
        let b = BrowserTab(url: URL(string: "https://b.test"))
        store.add(a)
        store.add(b)
        store.close(b.id, remember: false)
        #expect(!store.hasClosedTabs)
        #expect(store.selectedID == a.id)
        store.close(a.id)
        #expect(store.hasClosedTabs)
    }
}
