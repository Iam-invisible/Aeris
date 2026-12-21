import Foundation
import Testing
@testable import BrowserCore

@Suite("Shortcuts")
struct ShortcutTests {
    @Test func displayStringUsesMacOrder() {
        #expect(KeyShortcut("t", [.shift, .command]).displayString == "⇧⌘T")
        #expect(KeyShortcut(.left, [.option, .command]).displayString == "⌥⌘←")
        #expect(KeyShortcut("a", [.command, .shift, .option, .control]).displayString == "⌃⌥⇧⌘A")
        #expect(KeyShortcut(.space, [.control, .command]).displayString == "⌃⌘Space")
        #expect(KeyShortcut("T").key == "t")
    }

    @Test func modifierRule() {
        #expect(KeyShortcut("t", .option).hasRequiredModifier == false)
        #expect(KeyShortcut("t", .control).hasRequiredModifier)
        #expect(KeyShortcut(.f5, []).hasRequiredModifier)
        #expect(ShortcutMap.problem(with: KeyShortcut("k", .shift)) == .needsModifier)
        #expect(ShortcutMap.problem(with: KeyShortcut("k", [.option, .command])) == nil)
    }

    @Test func reservedShortcutsAreRefused() {
        #expect(ShortcutMap.problem(with: KeyShortcut("c")) == .reserved("Copy"))
        #expect(ShortcutMap.problem(with: KeyShortcut("3")) == nil)
        #expect(ShortcutMap.problem(with: KeyShortcut("9")) == nil)
        #expect(ShortcutMap.problem(with: KeyShortcut("2", .control)) == nil)
        #expect(ShortcutMap.problem(with: KeyShortcut("2", [.shift, .command])) == nil)
    }

    @Test(arguments: ShortcutPreset.allCases)
    func presetsHaveNoClashesOrReservedKeys(_ preset: ShortcutPreset) {
        let map = ShortcutMap(preset: preset)
        var seen: [KeyShortcut: ShortcutAction] = [:]
        for action in ShortcutAction.allCases {
            guard let shortcut = map.shortcut(for: action) else { continue }
            #expect(seen[shortcut] == nil, "\(preset): \(shortcut.displayString) is on \(action) and \(seen[shortcut]!)")
            #expect(ShortcutMap.problem(with: shortcut) == nil, "\(preset): \(action) uses \(shortcut.displayString)")
            seen[shortcut] = action
        }
        // The preset itself is never "customized".
        #expect(!map.hasCustomizations)
    }

    @Test(arguments: ShortcutPreset.allCases)
    func quickMenuUsesOptionCommandT(_ preset: ShortcutPreset) {
        #expect(ShortcutMap(preset: preset).shortcut(for: .quickMenu) == KeyShortcut("t", [.option, .command]))
        #expect(ShortcutAction.quickMenu.group == .view)
    }

    @Test func presetsDiffer() {
        #expect(ShortcutMap(preset: .arc).shortcut(for: .toggleSidebar) == KeyShortcut("s"))
        #expect(ShortcutMap(preset: .safari).shortcut(for: .toggleSidebar) == KeyShortcut("l", [.shift, .command]))
        #expect(ShortcutMap(preset: .chrome).shortcut(for: .nextTab) == KeyShortcut(.right, [.option, .command]))
        #expect(ShortcutMap(preset: .chrome).shortcut(for: .nextSpace) == KeyShortcut(.right, [.control, .command]))
        #expect(ShortcutPreset.chrome.ctrlTabBehavior == .inOrder)
        #expect(ShortcutPreset.arc.ctrlTabBehavior == .recentlyUsed)
    }

    @Test func assigningTakesTheShortcutFromAnotherCommand() {
        let map = ShortcutMap(preset: .arc)
        let (overrides, removed) = map.assigning(KeyShortcut("t"), to: .notes)
        #expect(removed == .newTab)
        let changed = ShortcutMap(preset: .arc, overrides: overrides)
        #expect(changed.shortcut(for: .notes) == KeyShortcut("t"))
        #expect(changed.shortcut(for: .newTab) == nil)
        #expect(changed.isCustomized(.notes) && changed.isCustomized(.newTab))
        #expect(changed.action(using: KeyShortcut("t")) == .notes)
    }

    @Test func assigningThePresetValueRemovesTheOverride() {
        let map = ShortcutMap(preset: .arc)
        let first = ShortcutMap(preset: .arc, overrides: map.assigning(KeyShortcut("k", [.option, .command]), to: .notes).overrides)
        #expect(first.overrides.count == 1)
        let back = first.assigning(KeyShortcut("n", [.option, .command]), to: .notes)
        #expect(back.overrides.isEmpty)
        #expect(back.removedFrom == nil)
    }

    @Test func removingAndResetting() {
        let map = ShortcutMap(preset: .arc)
        let removed = ShortcutMap(preset: .arc, overrides: map.assigning(nil, to: .reader).overrides)
        #expect(removed.shortcut(for: .reader) == nil)
        #expect(removed.isCustomized(.reader))
        #expect(ShortcutMap(preset: .arc, overrides: removed.resetting(.reader)).shortcut(for: .reader)
            == KeyShortcut("r", [.shift, .command]))
    }

    @Test func overridesWinOverAnotherPreset() {
        // ⌥⌘→ was given to Next Tab with Arc; switching to Chrome must not put it on two commands.
        let overrides = [ShortcutOverride(action: .notes, shortcut: KeyShortcut(.right, [.option, .command]))]
        let chrome = ShortcutMap(preset: .chrome, overrides: overrides)
        #expect(chrome.shortcut(for: .notes) == KeyShortcut(.right, [.option, .command]))
        #expect(chrome.shortcut(for: .nextTab) == nil)
    }

    @Test func settingsDecodeSkipsUnknownCommands() throws {
        var settings = BrowserSettings()
        settings.shortcutPreset = .safari
        settings.customShortcuts = [ShortcutOverride(action: .reader, shortcut: nil)]
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
        var list = try #require(json["customShortcuts"] as? [Any])
        list.append(["action": "someFutureCommand", "shortcut": ["key": "k", "modifiers": ["rawValue": 8]]])
        json["customShortcuts"] = list
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.shortcutPreset == .safari)
        #expect(decoded.customShortcuts == [ShortcutOverride(action: .reader, shortcut: nil)])
    }

    @Test func optInFeaturesStartOff() {
        var settings = BrowserSettings()
        #expect(!settings.isEnabled(.assistant))
        #expect(settings.offFeatures == [.assistant, .askBar])
        settings.setEnabled(.assistant, true)
        settings.setEnabled(.askBar, true)
        settings.setEnabled(.reader, false)
        #expect(settings.isEnabled(.assistant))
        #expect(settings.offFeatures == [.reader])
    }
}
