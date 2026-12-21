import Foundation
import Testing
@testable import Import

@Suite("Orion")
struct OrionTests {
    static func entry(_ id: String, parent: String?, index: Int, title: String, url: String? = nil,
                      managed: Bool = false) -> [String: Any] {
        var entry: [String: Any] = ["id": id, "index": index, "title": title, "dateAdded": 1_700_000_000_000.0,
                                    "type": url == nil ? "folder" : "bookmark"]
        if let parent { entry["parentId"] = parent }
        if let url { entry["url"] = url }
        if managed { entry["unmodifiable"] = "managed" }
        return entry
    }

    static func favourites() throws -> Data {
        let entries = [
            entry("0", parent: nil, index: 0, title: "", managed: true),
            entry("1", parent: "0", index: 1, title: "Bookmarks Bar", managed: true),
            entry("2", parent: "0", index: 2, title: "Bookmarks", managed: true),
            entry("3", parent: "0", index: 0, title: "Favorites", managed: true),
            entry("F1", parent: "3", index: 0, title: "Favorite", url: "https://fav.example/"),
            entry("B2", parent: "1", index: 1, title: "Second on bar", url: "https://second.example/"),
            entry("B1", parent: "1", index: 0, title: "First on bar", url: "https://first.example/"),
            entry("D1", parent: "2", index: 0, title: "Projects"),
            entry("D2", parent: "D1", index: 0, title: "Nested"),
            entry("N1", parent: "D2", index: 0, title: "Deep", url: "https://deep.example/"),
            entry("X1", parent: "2", index: 1, title: "Browser page", url: "chrome://settings"),
        ]
        return try plistData(Dictionary(uniqueKeysWithValues: entries.map { ($0["id"] as! String, $0) }))
    }

    @Test func readsBookmarksInIndexOrder() throws {
        let bookmarks = try OrionReader.bookmarks(try Self.favourites())
        #expect(bookmarks.map(\.title) == ["Favorite", "First on bar", "Second on bar", "Deep"])
        #expect(bookmarks.map(\.folder) == [[], [], [], ["Projects", "Nested"]])
    }

    @Test func readsHistoryWithTextTimestamps() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("history")
        try makeSQLite(at: file, """
        CREATE TABLE history_items (ID INTEGER PRIMARY KEY AUTOINCREMENT, URL TEXT, TITLE TEXT, HOST TEXT,
          LAST_VISIT_TIME TIMESTAMP DEFAULT CURRENT_TIMESTAMP, VISIT_COUNT INTEGER, TYPED_COUNT INTEGER);
        INSERT INTO history_items(URL, TITLE, HOST, LAST_VISIT_TIME, VISIT_COUNT, TYPED_COUNT) VALUES
          ('https://a.example/', 'A', 'a.example', '2023-11-14 22:13:20', 5, 2),
          ('https://b.example/', 'B', 'b.example', '2020-09-13 12:26:40', 1, 0),
          ('orion://settings', 'S', '', '2024-01-01 00:00:00', 1, 0);
        """)
        let visits = try OrionReader.history(file, limit: 100)
        #expect(visits.map(\.title) == ["A", "B"])
        #expect(visits[0].lastVisit == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(visits[1].lastVisit == Date(timeIntervalSince1970: 1_600_000_000))
        #expect(visits[0].typedCount == 2)
    }

    @Test func findsProfilesFromPlist() throws {
        let home = try TempFolder()
        defer { home.remove() }
        let root = try home.folder("Library/Application Support/Orion")
        try home.write(try plistData([
            "defaults": ["identifier": "Defaults", "name": "Main", "color": 1],
            "profiles": [["identifier": "AAAA", "name": "Work"], ["identifier": "BBBB", "name": "Empty"],
                         ["identifier": "../escape", "name": "Bad"]],
        ]), to: "Library/Application Support/Orion/profiles")
        try home.write(try Self.favourites(), to: "Library/Application Support/Orion/Defaults/favourites.plist")
        try home.write(try Self.favourites(), to: "Library/Application Support/Orion/AAAA/favourites.plist")
        try home.folder("Library/Application Support/Orion/BBBB")

        let profiles = OrionReader.profiles(in: root)
        #expect(profiles.map(\.name) == ["Main", "Work"])

        let orion = try #require(BrowserDetector.detect(home: home.url).first { $0.id == "orion" })
        #expect(orion.family == .orion)
        let data = try BrowserImporter.readNow(orion, profile: orion.profiles[1], kinds: Set(ImportKind.allCases))
        #expect(data.bookmarks.count == 4)
        #expect(data.tabGroups.isEmpty && data.extensions.isEmpty)
    }
}
