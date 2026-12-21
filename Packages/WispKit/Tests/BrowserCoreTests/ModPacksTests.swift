import Foundation
import Testing
@testable import BrowserCore

@Suite struct ModPacksTests {
    /// A new person after setup's starter set.
    private func starter() -> BrowserSettings {
        var settings = BrowserSettings()
        settings.startWithEverydayTools()
        return settings
    }

    @Test func packsOnlyNameRealToolsAndLooks() {
        for pack in ModPack.allCases {
            #expect(pack.tools.allSatisfy { !$0.isCore && !ModPack.everyday.contains($0) }, "\(pack)")
            #expect(pack.mods.count == pack.tools.count + pack.looks.count, "\(pack) names a mod that doesn't exist")
            // Requirements are in the pack, so unpicking it takes them out too.
            for tool in pack.tools { #expect(Set(tool.requirements).isSubset(of: pack.tools), "\(pack): \(tool)") }
        }
    }

    @Test func starterSetIsTheEverydayToolsAndCoreFeatures() {
        let settings = starter()
        #expect(Set(settings.installedTools.compactMap(\.feature)) == Set(ModPack.everyday))
        #expect(settings.isEnabled(.passwords) && settings.isEnabled(.media) && settings.isEnabled(.mods))
        #expect(settings.chosenPacks.isEmpty)
    }

    @Test func pickingAPackInstallsAllOfIt() {
        var settings = starter()
        settings.choose(.play, true)
        #expect(settings.isChosen(.play) && settings.chosenPacks == [.play])
        #expect(settings.isEnabled(.miniPlayer) && settings.mods.isOn("keys.mechanical") && settings.mods.isOn("sounds.retro"))
        #expect(!settings.isEnabled(.quiz))
    }

    @Test func unpickingKeepsWhatAnotherPickedPackShares() {
        var settings = starter()
        settings.choose(.student, true)
        settings.choose(.work, true)
        settings.choose(.student, false)
        #expect(!settings.isEnabled(.quiz) && !settings.isEnabled(.lectureMode))
        #expect(settings.isEnabled(.focus) && settings.isEnabled(.notes) && settings.isEnabled(.assistant), "Work has these too")
        #expect(settings.chosenPacks == [.work])
        #expect(!settings.mods.isInstalled("style.highlighter"))
    }

    @Test func justBrowsingGoesBackToTheStarterSet() {
        var settings = starter()
        settings.choose(.student, true)
        settings.choose(.play, true)
        settings.chooseNoPacks()
        #expect(settings.chosenPacks.isEmpty)
        #expect(Set(settings.installedTools.compactMap(\.feature)) == Set(ModPack.everyday))
        #expect(settings.mods.installedIDs.isEmpty)
    }

    @Test func unpickingNeverTakesEverydayTools() {
        var settings = BrowserSettings() // an existing setup: everything on
        settings.choose(.student, true)
        settings.choose(.student, false)
        #expect(ModPack.everyday.allSatisfy(settings.isEnabled))
    }
}
