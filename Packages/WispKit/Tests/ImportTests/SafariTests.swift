import Foundation
import Testing
@testable import Import

@Suite("Safari")
struct SafariTests {
    static func leaf(_ title: String, _ url: String) -> [String: Any] {
        ["WebBookmarkType": "WebBookmarkTypeLeaf", "URLString": url, "URIDictionary": ["title": title],
         "WebBookmarkUUID": UUID().uuidString]
    }

    static func list(_ title: String, _ children: [[String: Any]], identifier: String? = nil) -> [String: Any] {
        var list: [String: Any] = ["WebBookmarkType": "WebBookmarkTypeList", "Title": title, "Children": children]
        if let identifier { list["WebBookmarkIdentifier"] = identifier }
        return list
    }

    static func bookmarksPlist() throws -> Data {
        try plistData(list("", [
            ["WebBookmarkType": "WebBookmarkTypeProxy", "Title": "History", "WebBookmarkIdentifier": "History"],
            list("BookmarksBar", [
                leaf("Bar item", "https://bar.example/"),
                list("Work", [leaf("Docs", "https://docs.example/"), list("Deep", [leaf("Deeper", "http://deep.example/")])]),
                leaf("Local file", "file:///Users/someone/page.html"),
            ]),
            list("BookmarksMenu", [leaf("Menu item", "https://menu.example/")]),
            list("Top level folder", [leaf("Loose", "https://loose.example/")]),
            list("com.apple.ReadingList", [leaf("Read later", "https://later.example/")],
                 identifier: "com.apple.ReadingList"),
        ]))
    }

    @Test func readsBookmarksWithoutRootNames() throws {
        let bookmarks = try SafariBookmarksReader.read(try Self.bookmarksPlist())
        #expect(bookmarks.map(\.title) == ["Bar item", "Docs", "Deeper", "Menu item", "Loose"])
        #expect(bookmarks.map(\.folder) == [[], ["Work"], ["Work", "Deep"], [], ["Top level folder"]])
        #expect(bookmarks.allSatisfy { !$0.isFavorite })
    }

    @Test func rejectsGarbage() {
        #expect(throws: (any Error).self) { try SafariBookmarksReader.read(Data("nope".utf8)) }
    }

    @Test func readsHistoryWithLatestVisitAndTitle() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History.db")
        try makeSQLite(at: file, """
        CREATE TABLE history_items(id INTEGER PRIMARY KEY, url TEXT NOT NULL UNIQUE, domain_expansion TEXT NULL,
          visit_count INTEGER NOT NULL);
        CREATE TABLE history_visits(id INTEGER PRIMARY KEY, history_item INTEGER NOT NULL, visit_time REAL NOT NULL,
          title TEXT NULL, load_successful BOOLEAN NOT NULL DEFAULT 1);
        INSERT INTO history_items VALUES (1, 'https://a.example/', NULL, 3), (2, 'https://b.example/', NULL, 1),
          (3, 'file:///tmp/x.html', NULL, 5), (4, 'https://unvisited.example/', NULL, 0);
        INSERT INTO history_visits(id, history_item, visit_time, title) VALUES
          (1, 1, \(Stamp.safari(1_600_000_000)), 'A old title'),
          (2, 1, \(Stamp.safari(1_700_000_000)), 'A new title'),
          (3, 1, \(Stamp.safari(1_700_000_100)), NULL),
          (4, 2, \(Stamp.safari(1_650_000_000)), 'B'),
          (5, 3, \(Stamp.safari(1_750_000_000)), 'File');
        """)
        let visits = try SafariHistoryReader.read(file, limit: 100)
        #expect(visits.map(\.url.host) == ["a.example", "b.example"])
        #expect(visits[0].title == "A new title")
        #expect(visits[0].lastVisit == Date(timeIntervalSince1970: 1_700_000_100))
        #expect(visits[0].visitCount == 3)
        #expect(visits[1].lastVisit == Date(timeIntervalSince1970: 1_650_000_000))
        #expect(try SafariHistoryReader.read(file, limit: 1).count == 1)
    }

    @Test func unreadableSafariAsksForFullDiskAccess() throws {
        let home = try TempFolder()
        defer { home.remove() }
        try home.write(try Self.bookmarksPlist(), to: "Library/Safari/Bookmarks.plist")
        #expect(FullDiskAccess.isGranted(home: home.url))

        let plist = home.url.appendingPathComponent("Library/Safari/Bookmarks.plist")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: plist.path)
        #expect(!FullDiskAccess.isGranted(home: home.url))

        let safari = try #require(BrowserDetector.detect(home: home.url).first { $0.id == "safari" })
        #expect(safari.needsFullDiskAccess)
        #expect(throws: ImportError.needsFullDiskAccess(browser: "Safari")) {
            try BrowserImporter.readNow(safari, profile: safari.profiles[0], kinds: [.bookmarks, .history])
        }
    }

    @Test func readableSafariImports() throws {
        let home = try TempFolder()
        defer { home.remove() }
        try home.write(try Self.bookmarksPlist(), to: "Library/Safari/Bookmarks.plist")
        let safari = try #require(BrowserDetector.detect(home: home.url).first { $0.id == "safari" })
        #expect(!safari.needsFullDiskAccess)
        #expect(safari.bundleIdentifier == "com.apple.Safari")
        let data = try BrowserImporter.readNow(safari, profile: safari.profiles[0], kinds: [.bookmarks, .history])
        #expect(data.bookmarks.count == 5)
        #expect(data.history.isEmpty)
    }
}
