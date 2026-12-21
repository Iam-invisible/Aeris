import Foundation
import Testing
@testable import BrowserCore

/// Tools that are off stay findable, and one pick turns them on.
@Suite struct ToolStatusTests {
    private let all = WispTool.allCases

    @Test func slashListsEveryToolAndPutsOnesWaitingForAPageLast() {
        let rows = ToolSearch.rows("/", in: all) { $0 == .reader ? .off : $0 == .translate ? .needsPage : .ready }
        #expect(rows.count == all.count)
        let page = rows.filter { $0.tool.category == .page }
        #expect(page.suffix(2) == [ToolRow(.reader, .off), ToolRow(.translate, .needsPage)])
        #expect(rows.last == ToolRow(.translate, .needsPage))
        let order = rows.dropLast().map { WispToolCategory.allCases.firstIndex(of: $0.tool.category)! }
        #expect(order == order.sorted())
    }

    @Test func slashKeepsThePlacesCategoryOrderEvenWhenItsToolsAreOff() {
        let tools = ToolSearch.ordered(for: .study)
        let rows = ToolSearch.rows("/", in: tools) { $0.category == .study ? .off : .ready }
        #expect(rows.first?.tool.category == tools.first?.category)
    }

    @Test func typingAnOffToolsNameOffersIt() {
        let rows = ToolSearch.rows("reader", in: all) { $0 == .reader ? .off : .ready }
        #expect(rows.first == ToolRow(.reader, .off))
        #expect(ToolSearch.rows("/reader", in: all) { _ in .off }.first == ToolRow(.reader, .off))
    }

    @Test func plainWordsOfferAtMostOneToolThatCantRun() {
        #expect(ToolSearch.rows("notes", in: all) { _ in .off }.count == 1)
        // Two letters, or letters scattered through a title, aren't enough for a tool that's off.
        #expect(ToolSearch.rows("no", in: all) { _ in .off }.isEmpty)
        #expect(ToolSearch.rows("rdr", in: all) { _ in .off }.isEmpty)
        #expect(ToolSearch.rows("rdr", in: all) { _ in .ready }.contains(ToolRow(.reader, .ready)))
        #expect(ToolSearch.rows("best pizza near me", in: all) { _ in .off }.isEmpty)
    }

    @Test func hiddenToolsStayHidden() {
        #expect(ToolSearch.rows("/", in: all) { _ in nil }.isEmpty)
        #expect(!ToolSearch.rows("/", in: all) { $0 == .notes ? nil : .ready }.contains { $0.tool == .notes })
    }

    @Test func turningOnAnyToolMakesItOnAndTouchesNothingElse() {
        var off = BrowserSettings()
        for feature in BrowserFeature.allCases { off.setEnabled(feature, false) }
        for tool in AssistantTool.allCases where tool.supportedModes.contains(.off) { off.assistantModes[tool] = .off }
        off.conveniences.citations = false
        off.conveniences.dueDates = false
        off.conveniences.highlights = false
        off.conveniences.knownIdeas = false
        off.conveniences.rewind = false
        for tool in WispTool.allCases {
            var settings = off
            settings.turnOn(tool)
            #expect(settings.isOn(tool), "\(tool)")
            #expect(Set(BrowserFeature.allCases.filter(settings.isEnabled)) == Set(tool.requiredFeatures), "\(tool)")
        }
    }

    @Test func turningOnKeepsAnAutomaticMode() {
        var settings = BrowserSettings()
        settings.assistantModes[.pageSummaries] = .automatic
        #expect(!settings.isOn(.summarize)) // the Assistant starts off
        settings.turnOn(.summarize)
        #expect(settings.assistantMode(.pageSummaries) == .automatic)
    }

    @Test func darkPagesSwitchTurnsOnItsFeature() {
        var settings = BrowserSettings()
        settings.setEnabled(.darkMode, false)
        settings.darkPages = .always
        #expect(!settings.darkPagesOn)
        settings.darkPagesOn = true
        #expect(settings.isEnabled(.darkMode) && settings.darkPages == .always && settings.darkPagesOn)
        settings.darkPagesOn = false
        #expect(settings.darkPages == .off && settings.isEnabled(.darkMode))
    }

    @Test func darkToolChangesThePageInFrontWhateverTheSettingWas() {
        for mode in DarkPagesMode.allCases {
            for systemIsDark in [true, false] {
                for off in [Set<String>(), ["example.com"]] {
                    let before = DarkPagesPolicy.isDark(host: "www.example.com", mode: mode, offSites: off, systemIsDark: systemIsDark)
                    let next = DarkPagesPolicy.toggled(host: "www.example.com", mode: mode, offSites: off, systemIsDark: systemIsDark)
                    #expect(DarkPagesPolicy.isDark(host: "www.example.com", mode: next.mode, offSites: next.offSites,
                                                   systemIsDark: systemIsDark) == !before)
                }
            }
        }
        // Making one site bright leaves the others dark; with no page it's the whole setting.
        #expect(DarkPagesPolicy.toggled(host: "a.com", mode: .always, offSites: [], systemIsDark: false).mode == .always)
        #expect(DarkPagesPolicy.toggled(host: nil, mode: .always, offSites: [], systemIsDark: false).mode == .off)
        #expect(DarkPagesPolicy.toggled(host: nil, mode: .off, offSites: [], systemIsDark: false).mode == .always)
    }
}
