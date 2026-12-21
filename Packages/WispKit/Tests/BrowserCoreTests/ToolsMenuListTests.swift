import Testing
@testable import BrowserCore

/// What the Tools menu lists in each place.
@Suite struct ToolsMenuListTests {
    @Test(arguments: SpacePlace.allCases)
    func placeShowsItsOwnToolsWhenEverythingIsOn(_ place: SpacePlace) {
        let list = ToolsMenuList(place: place) { _ in .ready }
        #expect(place.menuTools.count <= ToolsMenuList.limit)
        #expect(Set(list.page + list.anytime) == Set(place.menuTools))
        #expect(list.page.allSatisfy(\.needsPage) && !list.anytime.contains(where: \.needsPage))
        #expect(!list.page.isEmpty && !list.anytime.isEmpty)
        // The panic button has its own fixed row.
        #expect(!place.menuTools.contains(.panic))
    }

    @Test func offAndHiddenToolsAreLeftOutAndOtherPlacesFillTheRoom() {
        let list = ToolsMenuList(place: .study) { tool in
            tool.category == .study ? .off : tool == .notes ? nil : .ready
        }
        let shown = list.page + list.anytime
        #expect(!shown.contains { $0.category == .study } && !shown.contains(.notes))
        #expect(shown.contains(.reader) && shown.contains(.focus))
        #expect(!shown.contains(.webInspector))
        #expect(shown.count <= ToolsMenuList.limit && Set(shown).count == shown.count)
    }

    @Test func toolsWaitingForAPageStaySoTheMenuKeepsItsShape() {
        let here = ToolsMenuList(place: .everyday) { _ in .ready }
        let startPage = ToolsMenuList(place: .everyday) { $0.needsPage ? .needsPage : .ready }
        #expect(here == startPage)
    }
}
