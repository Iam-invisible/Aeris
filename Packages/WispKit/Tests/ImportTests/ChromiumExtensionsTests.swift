import Foundation
import Testing
@testable import Import

@Suite("Chromium extensions")
struct ChromiumExtensionsTests {
    static let store = String(repeating: "a", count: 32)
    static let updateURL = String(repeating: "b", count: 32)
    static let localized = String(repeating: "c", count: 32)
    static let disabled = String(repeating: "d", count: 32)
    static let oldDisabled = String(repeating: "e", count: 32)
    static let maskDisabled = String(repeating: "f", count: 32)
    static let component = String(repeating: "g", count: 32)
    static let byDefault = String(repeating: "h", count: 32)
    static let theme = String(repeating: "i", count: 32)
    static let unresolved = String(repeating: "j", count: 32)
    static let edgeStore = String(repeating: "k", count: 32)
    static let policy = String(repeating: "l", count: 32)

    func makeProfile(_ folder: TempFolder) throws -> URL {
        let profile = try folder.folder("Default")
        let secure: [String: Any] = ["extensions": ["settings": [
            Self.store: ["from_webstore": true, "location": 1, "disable_reasons": [Int](),
                         "manifest": ["name": "Store One", "version": "1.0"]],
            Self.updateURL: ["from_webstore": false, "location": 1,
                             "manifest": ["name": "Updater", "update_url": "https://clients2.google.com/service/update2/crx"]],
            Self.localized: ["from_webstore": true, "location": 1, "path": "\(Self.localized)/2.0_0",
                             "manifest": ["name": "__MSG_appName__", "default_locale": "de", "version": "2.0"]],
            Self.disabled: ["from_webstore": true, "location": 1, "disable_reasons": [1],
                            "manifest": ["name": "Off"]],
            Self.maskDisabled: ["from_webstore": true, "location": 1, "disable_reasons": 1, "manifest": ["name": "Mask"]],
            Self.component: ["from_webstore": false, "location": 5, "manifest": ["name": "Built in"]],
            Self.byDefault: ["from_webstore": true, "location": 1, "was_installed_by_default": true,
                             "manifest": ["name": "Preinstalled"]],
            Self.theme: ["from_webstore": true, "location": 1, "manifest": ["name": "Theme", "theme": [String: Any]()]],
            Self.unresolved: ["from_webstore": true, "location": 1, "manifest": ["name": "__MSG_missing__"]],
            Self.edgeStore: ["from_webstore": false, "location": 1,
                             "manifest": ["name": "Edge", "update_url": "https://edge.microsoft.com/extensionwebstorebase/v1/crx"]],
            Self.policy: ["from_webstore": true, "location": 9, "manifest": ["name": "Policy"]],
            "not-a-store-id": ["from_webstore": true, "location": 1, "manifest": ["name": "Bad"]],
        ]]]
        try folder.write(jsonData(secure), to: "Default/Secure Preferences")
        // Older builds keep `state` in Preferences; values merge with Secure Preferences.
        let preferences: [String: Any] = ["extensions": ["settings": [
            Self.oldDisabled: ["from_webstore": true, "location": 1, "state": 0, "manifest": ["name": "Old off"]],
        ]]]
        try folder.write(jsonData(preferences), to: "Default/Preferences")
        try folder.write(#"{"appName": {"message": "Lokalisiert"}}"#,
                         to: "Default/Extensions/\(Self.localized)/2.0_0/_locales/de/messages.json")
        return profile
    }

    @Test func keepsOnlyStoreExtensions() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let extensions = ChromiumExtensionsReader.read(profile: try makeProfile(folder))
        #expect(Set(extensions.map(\.id)) == [Self.store, Self.updateURL, Self.localized, Self.disabled,
                                              Self.oldDisabled, Self.maskDisabled, Self.unresolved])
    }

    @Test func resolvesNamesAndEnabledState() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let byID = Dictionary(uniqueKeysWithValues: ChromiumExtensionsReader.read(profile: try makeProfile(folder))
            .map { ($0.id, $0) })
        #expect(byID[Self.localized]?.name == "Lokalisiert")
        #expect(byID[Self.unresolved]?.name == Self.unresolved)
        #expect(byID[Self.store]?.name == "Store One")
        #expect(byID[Self.store]?.isEnabled == true)
        #expect(byID[Self.updateURL]?.isEnabled == true)
        #expect(byID[Self.disabled]?.isEnabled == false)
        #expect(byID[Self.maskDisabled]?.isEnabled == false)
        #expect(byID[Self.oldDisabled]?.isEnabled == false)
    }

    @Test func storeIDsAre32LettersAToP() {
        #expect(ChromiumExtensionsReader.isStoreID(String(repeating: "p", count: 32)))
        #expect(!ChromiumExtensionsReader.isStoreID(String(repeating: "q", count: 32)))
        #expect(!ChromiumExtensionsReader.isStoreID(String(repeating: "a", count: 31)))
    }

    @Test func missingPreferencesAreEmpty() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        #expect(ChromiumExtensionsReader.read(profile: folder.url).isEmpty)
    }
}
