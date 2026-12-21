import Foundation
import Testing
@testable import Import

@Suite("Browser importer")
struct BrowserImporterTests {
    static let support = "Library/Application Support/"

    func makeChrome(_ home: TempFolder) throws -> DetectedBrowser {
        let profile = Self.support + "Google/Chrome/Default/"
        try home.write(ChromiumBookmarksTests.file, to: profile + "Bookmarks")
        try ChromiumHistoryTests.makeHistory(at: home.url.appendingPathComponent(profile + "History"))
        try home.write(ChromiumSessionTests.session().data, to: profile + "Sessions/Session_13400000000000000")
        try home.write(try jsonData(["extensions": ["settings": [
            String(repeating: "a", count: 32): ["from_webstore": true, "location": 1, "manifest": ["name": "Ext"]],
        ]]]), to: profile + "Secure Preferences")
        return try #require(BrowserDetector.detect(home: home.url).first)
    }

    @Test func readsEverythingFromAChromeProfile() async throws {
        let home = try TempFolder()
        defer { home.remove() }
        let chrome = try makeChrome(home)
        let data = try await BrowserImporter.read(chrome, profile: chrome.profiles[0], kinds: Set(ImportKind.allCases))
        #expect(data.bookmarks.count == 5)
        #expect(data.history.count == 3)
        #expect(data.tabGroups.count == 2)
        #expect(data.extensions.map(\.name) == ["Ext"])
    }

    @Test func readsOnlyTheChosenKinds() async throws {
        let home = try TempFolder()
        defer { home.remove() }
        let chrome = try makeChrome(home)
        let data = try await BrowserImporter.read(chrome, profile: chrome.profiles[0], kinds: [.history])
        #expect(data.bookmarks.isEmpty && data.tabGroups.isEmpty && data.extensions.isEmpty)
        #expect(data.history.count == 3)
    }

    @Test func oneBrokenKindDoesNotSinkTheRest() throws {
        let home = try TempFolder()
        defer { home.remove() }
        let chrome = try makeChrome(home)
        try home.write("{ broken", to: Self.support + "Google/Chrome/Default/Bookmarks")
        let data = try BrowserImporter.readNow(chrome, profile: chrome.profiles[0], kinds: [.bookmarks, .history])
        #expect(data.bookmarks.isEmpty)
        #expect(data.history.count == 3)

        #expect(throws: ImportError.unreadable(browser: "Google Chrome", kind: .bookmarks)) {
            try BrowserImporter.readNow(chrome, profile: chrome.profiles[0], kinds: [.bookmarks])
        }
    }

    @Test func missingFilesAreEmptyAndMissingProfilesThrow() throws {
        let home = try TempFolder()
        defer { home.remove() }
        let chrome = try makeChrome(home)
        let empty = BrowserProfile(name: "Empty", folder: try home.folder(Self.support + "Google/Chrome/Profile 9"))
        #expect(try BrowserImporter.readNow(chrome, profile: empty, kinds: Set(ImportKind.allCases)) == ImportedData())

        let gone = BrowserProfile(name: "Gone", folder: home.url.appendingPathComponent("nowhere"))
        #expect(throws: ImportError.profileNotFound(browser: "Google Chrome")) {
            try BrowserImporter.readNow(chrome, profile: gone, kinds: [.bookmarks])
        }
    }

    @Test func historyIsCapped() throws {
        let home = try TempFolder()
        defer { home.remove() }
        let chrome = try makeChrome(home)
        let data = try BrowserImporter.readNow(chrome, profile: chrome.profiles[0], kinds: [.history], historyLimit: 2)
        #expect(data.history.count == 2)
        #expect(BrowserImporter.historyLimit == 50_000)
    }

    @Test func arcUsesItsSidebarForTabsAndFavorites() async throws {
        let home = try TempFolder()
        defer { home.remove() }
        try home.write(ChromiumBookmarksTests.file, to: Self.support + "Arc/User Data/Default/Bookmarks")
        try home.write(try ArcSidebarTests.sidebar(), to: Self.support + "Arc/StorableSidebar.json")
        // A Chromium session file must be ignored for Arc: its Spaces come from the sidebar.
        try home.write(ChromiumSessionTests.session().data,
                       to: Self.support + "Arc/User Data/Default/Sessions/Session_13400000000000000")
        let arc = try #require(BrowserDetector.detect(home: home.url).first)
        #expect(arc.id == "arc")

        let tabsOnly = try await BrowserImporter.read(arc, profile: arc.profiles[0], kinds: [.tabs])
        #expect(tabsOnly.tabGroups.map(\.name) == ["Work", "Home"])
        #expect(tabsOnly.bookmarks.isEmpty)  // Favorites only come with bookmarks.

        let withBookmarks = try await BrowserImporter.read(arc, profile: arc.profiles[0], kinds: [.bookmarks])
        #expect(withBookmarks.bookmarks.filter(\.isFavorite).map(\.title) == ["Mail", "Calendar"])
        #expect(withBookmarks.bookmarks.count == 7)
        #expect(withBookmarks.tabGroups.isEmpty)
    }

    @Test func firefoxProfileReadsPlaces() throws {
        let home = try TempFolder()
        defer { home.remove() }
        try FirefoxTests.makePlaces(at: home.url.appendingPathComponent(Self.support + "Firefox/Profiles/a.default/places.sqlite"))
        let firefox = try #require(BrowserDetector.detect(home: home.url).first)
        #expect(firefox.id == "firefox")
        let data = try BrowserImporter.readNow(firefox, profile: firefox.profiles[0], kinds: Set(ImportKind.allCases))
        #expect(data.bookmarks.count == 6)
        #expect(data.history.count == 2)
        #expect(data.tabGroups.isEmpty)
    }
}
