import Foundation
import Testing
@testable import BrowserCore

/// Tools pinned to the top of the Tools menu.
@Suite struct PinnedToolsTests {
    @Test func pinningAddsAtTheEndAndPinningAgainRemoves() {
        var settings = BrowserSettings()
        settings.togglePin(.notes)
        settings.togglePin(.quizMe)
        #expect(settings.pinnedTools == [.notes, .quizMe] && settings.isPinned(.notes))
        settings.togglePin(.notes)
        #expect(settings.pinnedTools == [.quizMe])
    }

    @Test func pinsStopWhenTheMenuIsFullButUnpinningWorks() {
        var settings = BrowserSettings()
        for tool in WispTool.allCases { settings.togglePin(tool) }
        #expect(settings.pinnedTools.count == BrowserSettings.mostPinnedTools && !settings.canPinMoreTools)
        settings.togglePin(settings.pinnedTools[0])
        #expect(settings.canPinMoreTools)
    }

    @Test func toolsAlwaysInTheMenuCantBePinned() {
        var settings = BrowserSettings()
        for tool in [WispTool.panic, .settings, .tabOverview] { settings.togglePin(tool) }
        #expect(settings.pinnedTools.isEmpty)
    }

    @Test func pinsAreSavedAndUnknownOnesSkipped() throws {
        var settings = BrowserSettings()
        settings.togglePin(.webInspector)
        settings.togglePin(.notes)
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: data).pinnedTools == [.webInspector, .notes])
        let newer = Data(#"{"pinnedTools":["notes","fromTheFuture","reader"]}"#.utf8)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: newer).pinnedTools == [.notes, .reader])
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).pinnedTools.isEmpty)
    }

    @Test(arguments: SpacePlace.allCases)
    func pinnedToolsComeFirstInEveryPlace(_ place: SpacePlace) {
        let pinned: [WispTool] = [.webInspector, .soundMixer, .quizMe, .notes]
        let list = ToolsMenuList(place: place, pinned: pinned) { _ in .ready }
        #expect(list.page.starts(with: [.webInspector, .quizMe]))
        #expect(list.anytime.starts(with: [.soundMixer, .notes]))
        let shown = list.page + list.anytime
        #expect(Set(shown).count == shown.count)
        // Pins take the place of a Space's own tools rather than making the menu taller.
        #expect(max(list.page.count, list.anytime.count) <= ToolsMenuList.groupLimit)
    }

    @Test func everyPinShowsEvenWhenTheyAllShareAGroup() {
        let pinned = Array(WispTool.allCases.filter { $0.needsPage && $0.canBePinned }.prefix(BrowserSettings.mostPinnedTools))
        #expect(ToolsMenuList(place: .dev, pinned: pinned) { _ in .ready }.page == pinned)
    }

    @Test func aPinnedToolThatsOffWaitsOutsideTheMenu() {
        let list = ToolsMenuList(place: .dev, pinned: [.notes]) { $0 == .notes ? .off : .ready }
        #expect(!(list.page + list.anytime).contains(.notes))
    }
}
