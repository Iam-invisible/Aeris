import Foundation
import Testing
@testable import BrowserCore

@Suite("Assistant modes")
struct AssistantModeTests {
    @Test func defaultsKeepTodaysBehavior() {
        let modes = AssistantModes()
        for tool in AssistantTool.allCases where tool != .commandBarQuestions && tool != .memory {
            #expect(modes[tool] == .onRequest)
        }
        #expect(modes[.commandBarQuestions] == .automatic)
        #expect(modes[.memory] == .off) // keeping things between chats is opt-in
    }

    @Test func pageQuestionsCantBeAutomatic() {
        #expect(!AssistantTool.pageQuestions.supportedModes.contains(.automatic))
        var modes = AssistantModes()
        modes[.pageQuestions] = .automatic
        #expect(modes[.pageQuestions] == .onRequest)
        modes[.pageQuestions] = .off
        #expect(modes[.pageQuestions] == .off)
    }

    @Test func everyModeHasAnExplanation() {
        for tool in AssistantTool.allCases {
            for mode in tool.supportedModes {
                #expect(!tool.explanation(for: mode).isEmpty)
            }
        }
    }

    @Test func roundTripsAndSkipsUnknownNames() throws {
        var modes = AssistantModes()
        modes[.tabNames] = .automatic
        modes[.tidyTabs] = .off
        let data = try JSONEncoder().encode(modes)
        #expect(try JSONDecoder().decode(AssistantModes.self, from: data) == modes)

        let json = #"{"tabNames":"automatic","fromTheFuture":"automatic","tidyTabs":"sometimes","pageQuestions":"automatic"}"#
        let decoded = try JSONDecoder().decode(AssistantModes.self, from: Data(json.utf8))
        #expect(decoded[.tabNames] == .automatic)
        #expect(decoded[.tidyTabs] == .onRequest)       // unknown mode → default
        #expect(decoded[.pageQuestions] == .onRequest)  // unsupported mode → default
    }

    @Test func everythingIsOffWhileTheAssistantIsOff() {
        var settings = BrowserSettings()
        settings.assistantModes[.tabNames] = .automatic
        #expect(settings.assistantMode(.tabNames) == .off)
        settings.setEnabled(.assistant, true)
        #expect(settings.assistantMode(.tabNames) == .automatic)
        #expect(settings.assistantMode(.pageSummaries) == .onRequest)
    }

    @Test func settingsKeepModesAndOlderSettingsGetDefaults() throws {
        var settings = BrowserSettings()
        settings.assistantModes[.downloadNames] = .automatic
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.assistantModes[.downloadNames] == .automatic)

        let older = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(older.assistantModes == AssistantModes())
    }
}

@Suite("Tab names")
struct TabNamingTests {
    @Test func whichTitlesGetShortNames() {
        #expect(TabNaming.needsShortName("Web browser - Wikipedia"))
        #expect(TabNaming.needsShortName("Swift Programming Language | Apple Developer"))
        #expect(TabNaming.needsShortName("How to make the perfect sourdough bread at home in a week"))
        #expect(!TabNaming.needsShortName("Swift.org"))
        #expect(!TabNaming.needsShortName("Inbox (3)"))
        #expect(!TabNaming.needsShortName("A - B"))  // too short to bother
    }

    @Test func cleansSuggestions() {
        let title = "Web browser - Wikipedia, the free encyclopedia"
        #expect(TabNaming.sanitized("\"Web browser\"", original: title) == "Web browser")
        #expect(TabNaming.sanitized("Name: Web browsers.\nMore text", original: title) == "Web browsers")
        #expect(TabNaming.sanitized("  ", original: title) == nil)
        #expect(TabNaming.sanitized(title, original: title) == nil)          // not shorter
        let long = String(repeating: "word ", count: 20)
        let cut = try! #require(TabNaming.sanitized(long, original: long + "and more"))
        #expect(cut.count <= TabNaming.maxLength)
        #expect(!cut.hasSuffix(" "))
    }

    @Test func rejectsATitleCutShort() {
        #expect(TabNaming.sanitized("HTTP - Wiki", original: "HTTP - Wikipedia") == nil)
        #expect(TabNaming.sanitized("Docs | Apple", original: "Swift Docs | Apple Developer") == nil)
    }

    @Test func dropsTheSiteName() {
        #expect(TabNaming.withoutSiteName("HTTP - Wikipedia", host: "en.wikipedia.org") == "HTTP")
        #expect(TabNaming.withoutSiteName("GitHub - apple/swift", host: "github.com") == "apple/swift")
        #expect(TabNaming.withoutSiteName("Swift Concurrency | Apple Developer Documentation", host: "developer.apple.com")
            == "Swift Concurrency")
        #expect(TabNaming.withoutSiteName("Taxes - Budget", host: "example.com") == nil)
        #expect(TabNaming.withoutSiteName("Plain title", host: "example.com") == nil)
        #expect(TabNaming.withoutSiteName("HTTP - Wikipedia", host: nil) == nil)
    }

    @Test func keepsTheTitlesCapitalization() {
        #expect(TabNaming.sanitized("web browser", original: "Web browser - Wikipedia") == "Web browser")
        #expect(TabNaming.sanitized("swift concurrency", original: "Swift Concurrency | Apple Developer") == "Swift Concurrency")
        #expect(TabNaming.sanitized("cheap flights", original: "Book flights - Example") == "cheap flights")
    }

    @Test func typedNames() {
        #expect(TabNaming.typed("  Taxes  ") == "Taxes")
        #expect(TabNaming.typed("two\nlines") == "two lines")
        #expect(TabNaming.typed("   ") == nil)
    }

    @MainActor
    @Test func automaticNamesNeverReplaceTypedOnes() {
        let tab = BrowserTab(url: URL(string: "https://example.com"), title: "A long page title - Example site")
        tab.rename(to: "Mine", automatic: false)
        tab.rename(to: "Auto", automatic: true)
        #expect(tab.displayTitle == "Mine")
        #expect(tab.originalTitleIfRenamed == "A long page title - Example site")

        tab.rename(to: nil, automatic: false)
        tab.rename(to: "Auto", automatic: true)
        #expect(tab.displayTitle == "Auto")
        #expect(tab.customTitleIsAutomatic)
        tab.rename(to: "Better", automatic: true)
        #expect(tab.displayTitle == "Better")
        tab.rename(to: nil, automatic: false)
        #expect(tab.displayTitle == "A long page title - Example site")
        #expect(tab.originalTitleIfRenamed == nil)
    }

    @Test func savedTabsKeepTheirNames() throws {
        let tab = TabSnapshot(id: UUID(), url: nil, title: "Page", isPinned: false, interactionState: nil,
                              customTitle: "Mine", customTitleIsAutomatic: false)
        let decoded = try JSONDecoder().decode(TabSnapshot.self, from: JSONEncoder().encode(tab))
        #expect(decoded.customTitle == "Mine")
        #expect(decoded.customTitleIsAutomatic == false)

        let older = #"{"id":"5A1E0000-0000-4000-8000-000000000001","title":"Old","isPinned":false}"#
        let old = try JSONDecoder().decode(TabSnapshot.self, from: Data(older.utf8))
        #expect(old.customTitle == nil)
    }
}

@Suite("Tidy Tabs prompt")
struct TidyNudgeTests {
    @Test func offersOnceCrowdedThenAfterMoreTabs() {
        #expect(!TidyNudge.shouldOffer(tabCount: 14, lastOffered: nil))
        #expect(TidyNudge.shouldOffer(tabCount: 15, lastOffered: nil))
        #expect(!TidyNudge.shouldOffer(tabCount: 20, lastOffered: 15))
        #expect(TidyNudge.shouldOffer(tabCount: 25, lastOffered: 15))
    }

    @Test func forgetsOnceTheSpaceIsTidy() {
        #expect(TidyNudge.remembered(15, tabCount: 9) == nil)
        #expect(TidyNudge.remembered(15, tabCount: 16) == 15)
    }
}
