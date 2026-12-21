import Foundation
import Testing
@testable import BrowserCore

@Suite struct ModToolsTests {
    @Test func everyFeatureIsCoreOrInExactlyOneGroup() {
        for feature in BrowserFeature.allCases {
            let groups = ModToolGroup.allCases.filter { $0.features.contains(feature) }
            #expect(groups.count == (feature.isCore ? 0 : 1), "\(feature) is in \(groups)")
        }
        #expect(ModCatalog.tools.count == BrowserFeature.allCases.filter { !$0.isCore }.count)
        #expect(ModCatalog.mod(id: "tool.passwords") == nil && ModCatalog.mod(id: "tool.mods") == nil)
        #expect(ModCatalog.all.count == ModCatalog.looks.count + ModCatalog.tools.count)
    }

    @Test func toolsLookLikeTheirFeatures() {
        let reader = ModCatalog.tool(.reader)
        #expect(reader.id == "tool.reader" && reader.title == BrowserFeature.reader.displayName)
        #expect(reader.kind == .tool && reader.feature == .reader && reader.toolGroup == .everyday)
        #expect(reader.css == nil && reader.sizeDescription == "Built in" && reader.worksOn == "Aeris")
        #expect(!ModKind.tool.isOneAtATime && !ModKind.looks.contains(.tool))
    }

    @Test func installingAToolSwitchesItsFeatureAndWhatItNeeds() {
        var settings = BrowserSettings()
        let quiz = ModCatalog.tool(.quiz)
        settings.uninstall(quiz)
        #expect(!settings.isInstalled(quiz) && !settings.isEnabled(.quiz))
        #expect(settings.missingRequirements(of: quiz) == [.assistant]) // the assistant is opt-in, so it starts off
        settings.install(quiz)
        #expect(settings.isEnabled(.quiz) && settings.isEnabled(.assistant))
        #expect(settings.missingRequirements(of: quiz).isEmpty)
        #expect(settings.mods == ModSettings(), "tools never land in the Mods menu's list")
        #expect(settings.dependents(of: ModCatalog.tool(.assistant)).map(\.id).contains("tool.quiz"))
    }

    @Test func uninstallingAToolSwitchesItOffAndKeepsItsData() {
        var settings = BrowserSettings()
        settings.focusSites = ["example.com"]
        let focus = ModCatalog.tool(.focus)
        #expect(settings.isInstalled(focus)) // features start on
        settings.uninstall(focus)
        #expect(!settings.isEnabled(.focus) && settings.focusSites == ["example.com"])
        #expect(!settings.installedTools.contains(focus))
    }

    @Test func modSettingsIgnoreToolIds() {
        var mods = ModSettings()
        mods.install("tool.reader")
        mods.set("tool.focus", on: true)
        #expect(mods.installedIDs.isEmpty && mods.enabledIDs.isEmpty)
    }

    @Test func installedCountsToolsAndLooks() {
        var settings = BrowserSettings()
        let tools = settings.installedTools.count
        settings.install(ModCatalog.mod(id: "filter.sepia")!)
        #expect(settings.installedCount == tools + 1)
        #expect(settings.isInstalled(ModCatalog.mod(id: "filter.sepia")!))
    }

    @Test func searchFindsToolsByGroupAndName() {
        let study = Set(ModCatalog.search("study").map(\.id))
        #expect(study.isSuperset(of: ModCatalog.tools(in: .study).map(\.id)))
        #expect(ModCatalog.search("reader").map(\.id).contains("tool.reader"))
    }

    @Test func openGoesToThePaneThatHasTheFeature() {
        // Where Settings' search finds a tool by name, Open goes to the same pane.
        for tool in ModCatalog.tools {
            guard let feature = tool.feature,
                  let entry = SettingsCatalog.entries.first(where: { $0.title == feature.displayName }) else { continue }
            #expect(entry.pane == feature.settingsPane, "\(feature) opens \(feature.settingsPane), found in \(entry.pane)")
        }
    }
}
