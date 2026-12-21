import Foundation
import Testing
@testable import BrowserCore

@Suite("Settings search")
struct SettingsCatalogTests {
    func titles(_ text: String) -> [String] { SettingsCatalog.search(text).map(\.title) }

    @Test func findsByTitleKeywordAndSection() {
        #expect(titles("dark") == ["Dark mode for websites", "Light or dark"]) // title prefix first
        #expect(titles("ad blocker").contains("Shields"))
        #expect(titles("COOKIE").first == "Hide cookie banners") // title match first, case ignored
        #expect(titles("cookie").contains("Spaces")) // keyword "cookies"
        #expect(titles("privacy shields").contains("Clean links")) // section name counts
        #expect(titles("chrome").contains("Import from another browser"))
    }

    @Test func everyWordMustMatchAndEmptyFindsNothing() {
        #expect(titles("dark banana").isEmpty)
        #expect(titles("  ").isEmpty)
        #expect(titles("séarch engine").first == "Search engine") // accents ignored
    }

    @Test func everyPaneHasSomethingToFind() {
        for pane in SettingsPane.allCases {
            #expect(SettingsCatalog.entries.contains { $0.pane == pane }, "\(pane) has no entries")
        }
    }
}

@Suite("Setup")
struct SetupTests {
    @Test func memoryEstimateFollowsTabSleep() {
        #expect(MemoryEstimate.awakeTabs(openTabs: 20, sleep: .never) == 20)
        #expect(MemoryEstimate.awakeTabs(openTabs: 2, sleep: .oneHour) == 2)
        #expect(MemoryEstimate.megabytes(openTabs: 20, sleep: .never) == 430) // 30 + 20 × 20
        #expect(MemoryEstimate.megabytes(openTabs: 20, sleep: .fiveMinutes) == 90) // 30 + 3 × 20 + 17 × 0.2
        let sooner = TabSleepTimeout.allCases.map { MemoryEstimate.megabytes(openTabs: 20, sleep: $0) }
        #expect(sooner.first == sooner.max()) // "never" costs the most
    }

    @Test func existingSettingsSkipTheWelcomeScreen() throws {
        #expect(BrowserSettings().hasCompletedSetup == false) // a new install sees it
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"layout": "compactTop"}"#.utf8))
        #expect(old.hasCompletedSetup) // saved before onboarding existed
        #expect(old.appearance == .system)
        var done = BrowserSettings()
        done.hasCompletedSetup = false
        let roundTrip = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(done))
        #expect(roundTrip.hasCompletedSetup == false)
    }
}
