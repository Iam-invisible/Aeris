import Foundation
import Testing
@testable import Import

@Suite("Browser detection")
struct BrowserDetectorTests {
    static let support = "Library/Application Support/"
    static let bookmarks = #"{"roots": {"bookmark_bar": {"type": "folder", "children": [{"type": "url", "name": "A", "url": "https://a.example/"}]}}}"#

    @Test func findsInstalledBrowsersInOrder() throws {
        let home = try TempFolder()
        defer { home.remove() }
        // Chrome with two named profiles, a guest profile and a folder without data.
        try home.write(try jsonData(["profile": ["info_cache": [
            "Default": ["name": "Personal"], "Profile 2": ["name": "Work"], "Profile 10": ["name": ""],
        ]]]), to: Self.support + "Google/Chrome/Local State")
        try home.write(Self.bookmarks, to: Self.support + "Google/Chrome/Default/Bookmarks")
        try home.write("", to: Self.support + "Google/Chrome/Profile 2/History")
        try home.write("", to: Self.support + "Google/Chrome/Profile 10/History")
        try home.write("", to: Self.support + "Google/Chrome/Profile 3/Bookmarks")  // Not in Local State.
        try home.write("", to: Self.support + "Google/Chrome/Guest Profile/History")
        try home.folder(Self.support + "Google/Chrome/Crashpad")
        // Firefox-format Zen, Arc, an empty Vivaldi folder, Opera with files at the root, Safari.
        try makeSQLite(at: home.url.appendingPathComponent(Self.support + "zen/Profiles/x.Default/places.sqlite"),
                       "CREATE TABLE t(a);")
        try home.write(Self.bookmarks, to: Self.support + "Arc/User Data/Default/Bookmarks")
        try home.folder(Self.support + "Vivaldi/NativeMessagingHosts")
        try home.write(try jsonData(["profile": ["info_cache": ["com.operasoftware.Opera": ["name": "Opera"]]]]),
                       to: Self.support + "com.operasoftware.Opera/Local State")
        try home.write(Self.bookmarks, to: Self.support + "com.operasoftware.Opera/Bookmarks")
        try home.write("", to: "Library/Safari/Bookmarks.plist")

        let browsers = BrowserDetector.detect(home: home.url)
        #expect(browsers.map(\.id) == ["chrome", "arc", "safari", "zen", "opera"])

        let chrome = browsers[0]
        #expect(chrome.name == "Google Chrome")
        #expect(chrome.bundleIdentifier == "com.google.Chrome")
        #expect(chrome.family == .chromium)
        #expect(chrome.kinds == [.bookmarks, .history, .tabs, .extensions])
        #expect(chrome.profiles.map(\.name) == ["Personal", "Work", "Profile 10", "Profile 3"])
        #expect(!chrome.needsFullDiskAccess)

        #expect(browsers[1].family == .arc)
        #expect(browsers[1].bundleIdentifier == "company.thebrowser.Browser")
        #expect(browsers[2].kinds == [.bookmarks, .history])
        #expect(!browsers[2].needsFullDiskAccess)
        #expect(browsers[3].family == .firefox)
        #expect(browsers[3].profiles.map(\.name) == ["Default"])
        #expect(browsers[4].profiles.map(\.name) == ["Opera"])
        #expect(browsers[4].profiles[0].folder.lastPathComponent == "com.operasoftware.Opera")
    }

    @Test func emptyHomeFindsNothing() throws {
        let home = try TempFolder()
        defer { home.remove() }
        #expect(BrowserDetector.detect(home: home.url).isEmpty)
    }

    @Test func blockedChromiumFolderAsksForFullDiskAccess() throws {
        let home = try TempFolder()
        defer { home.remove() }
        try home.write(Self.bookmarks, to: Self.support + "BraveSoftware/Brave-Browser/Default/Bookmarks")
        let root = home.url.appendingPathComponent(Self.support + "BraveSoftware/Brave-Browser")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: root.path)

        let brave = try #require(BrowserDetector.detect(home: home.url).first)
        #expect(brave.id == "brave")
        #expect(brave.needsFullDiskAccess)
        #expect(brave.profiles.map(\.name) == ["Default"])
        #expect(throws: ImportError.needsFullDiskAccess(browser: "Brave")) {
            try BrowserImporter.readNow(brave, profile: brave.profiles[0], kinds: [.bookmarks])
        }
    }
}
