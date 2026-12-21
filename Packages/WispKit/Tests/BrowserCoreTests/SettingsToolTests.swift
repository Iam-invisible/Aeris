import Testing
@testable import BrowserCore

/// Settings ▸ Tools: every switch on one page.
@Suite struct SettingsToolTests {
    private let all = ModToolGroup.allCases.flatMap(\.settingsTools)

    @Test func everySwitchIsOnThePageOnce() {
        let expected = BrowserFeature.allCases.map(SettingsTool.feature) + ToolHelper.allCases.map(SettingsTool.helper)
        #expect(all.count == expected.count)
        #expect(Set(all) == Set(expected))
        #expect(Set(all.map(\.id)).count == all.count && Set(all.map(\.displayName)).count == all.count)
    }

    @Test func switchesFlipOnlyTheirOwnTool() {
        for tool in all {
            var settings = BrowserSettings()
            settings.set(tool, on: true)
            #expect(settings.isOn(tool), "\(tool)")
            settings.set(tool, on: false)
            #expect(!settings.isOn(tool), "\(tool)")
            settings.set(tool, on: true)
            #expect(settings.isOn(tool), "\(tool)")
        }
        var settings = BrowserSettings()
        settings.set(.feature(.notes), on: false)
        #expect(all.filter { !settings.isOn($0) }.count == all.filter { !BrowserSettings().isOn($0) }.count + 1)
    }

    @Test func toolsOnWithoutTheAssistantSaySoAndTurnItOn() {
        var settings = BrowserSettings()
        let quiz = SettingsTool.feature(.quiz)
        #expect(settings.isOn(quiz) && settings.isWaitingForAssistant(quiz)) // on from the start; the Assistant isn't
        settings.set(quiz, on: true)
        #expect(settings.isEnabled(.assistant) && !settings.isWaitingForAssistant(quiz))
        settings.assistantModes[.quizzes] = .off // its part of the Assistant, turned off
        #expect(settings.isWaitingForAssistant(quiz))
        settings.set(quiz, on: true)
        #expect(settings.assistantMode(.quizzes) == .onRequest)
        settings.set(quiz, on: false)
        #expect(!settings.isWaitingForAssistant(quiz)) // off is just off
        #expect(!settings.isWaitingForAssistant(.feature(.reader)))
    }

    @Test func searchOpensTheTool() {
        #expect(SettingsCatalog.search("distracting").first?.tool == .feature(.focus))
        #expect(SettingsCatalog.search("flashcards").first?.tool == .feature(.quiz))
        #expect(SettingsCatalog.search("live text").first?.tool == .helper(.liveText))
        // The old pages' names still lead here.
        for name in ["features", "power tools", "study"] {
            #expect(SettingsCatalog.search(name).contains { $0.pane == .tools }, "\(name)")
        }
        #expect(SettingsCatalog.search("study").contains { $0.title == "Lecture mode" })
    }

    @Test func everyToolCanBeFoundAndOnlyToolEntriesNameOne() {
        let found = Set(SettingsCatalog.entries.compactMap(\.tool))
        for tool in all {
            // Bangs, Passwords and Proton VPN have sections of their own, where search takes you.
            if case .feature(let feature) = tool, feature.settingsPane != .tools { continue }
            #expect(found.contains(tool), "\(tool) can't be found")
        }
        #expect(SettingsCatalog.entries.allSatisfy { $0.tool == nil || $0.pane == .tools })
    }
}
