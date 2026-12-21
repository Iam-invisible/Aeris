import Foundation
import Testing
@testable import Import

@Suite("Firefox and Zen")
struct FirefoxTests {
    static func makePlaces(at file: URL) throws {
        try makeSQLite(at: file, """
        CREATE TABLE moz_places(id INTEGER PRIMARY KEY, url LONGVARCHAR, title LONGVARCHAR, rev_host LONGVARCHAR,
          visit_count INTEGER DEFAULT 0, hidden INTEGER DEFAULT 0 NOT NULL, typed INTEGER DEFAULT 0 NOT NULL,
          frecency INTEGER, last_visit_date INTEGER, guid TEXT);
        CREATE TABLE moz_bookmarks(id INTEGER PRIMARY KEY, type INTEGER, fk INTEGER DEFAULT NULL, parent INTEGER,
          position INTEGER, title LONGVARCHAR, keyword_id INTEGER, folder_type TEXT, dateAdded INTEGER,
          lastModified INTEGER, guid TEXT);

        INSERT INTO moz_places(id, url, title, visit_count, hidden, typed, last_visit_date) VALUES
          (1, 'https://news.example/', 'News', 12, 0, 1, \(Stamp.firefox(1_700_000_000))),
          (2, 'https://old.example/', 'Old', 2, 0, 0, \(Stamp.firefox(1_500_000_000))),
          (3, 'https://hidden.example/', 'Hidden', 1, 1, 0, \(Stamp.firefox(1_700_000_500))),
          (4, 'place:sort=8', 'Query', 0, 0, 0, \(Stamp.firefox(1_700_000_600))),
          (5, 'https://bookmarked-only.example/', 'Never visited', 0, 0, 0, NULL),
          (6, 'about:config', 'Config', 3, 0, 0, \(Stamp.firefox(1_700_000_700)));

        INSERT INTO moz_bookmarks(id, type, fk, parent, position, title, guid) VALUES
          (1, 2, NULL, 0, 0, '', 'root________'),
          (2, 2, NULL, 1, 0, 'menu', 'menu________'),
          (3, 2, NULL, 1, 1, 'toolbar', 'toolbar_____'),
          (4, 2, NULL, 1, 2, 'tags', 'tags________'),
          (5, 2, NULL, 1, 3, 'unfiled', 'unfiled_____'),
          (6, 2, NULL, 1, 4, 'mobile', 'mobile______'),
          (10, 1, 1, 3, 0, 'Toolbar news', 'bm-a'),
          (11, 2, NULL, 3, 1, 'Reading', 'folder-a'),
          (12, 1, 2, 11, 0, NULL, 'bm-b'),
          (13, 3, NULL, 11, 1, NULL, 'sep-a'),
          (14, 2, NULL, 11, 2, 'Nested', 'folder-b'),
          (15, 1, 5, 14, 0, 'Deep', 'bm-c'),
          (16, 1, 1, 2, 0, 'Menu news', 'bm-d'),
          (17, 1, 6, 2, 1, 'Config', 'bm-e'),
          (18, 2, NULL, 4, 0, 'some-tag', 'tag-a'),
          (19, 1, 1, 18, 0, 'Tagged copy', 'bm-f'),
          (20, 1, 2, 5, 0, 'Other', 'bm-g'),
          (21, 1, 1, 6, 0, 'Phone', 'bm-h');
        """)
    }

    @Test func readsHistoryWithMicrosecondDates() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("places.sqlite")
        try Self.makePlaces(at: file)
        let visits = try FirefoxPlacesReader.history(file, limit: 100)
        #expect(visits.map(\.title) == ["News", "Old"])
        #expect(visits[0].lastVisit == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(visits[0].visitCount == 12)
        #expect(visits[0].typedCount == 1)
        #expect(try FirefoxPlacesReader.history(file, limit: 1).count == 1)
    }

    @Test func readsBookmarksWithFolderPaths() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("places.sqlite")
        try Self.makePlaces(at: file)
        let bookmarks = try FirefoxPlacesReader.bookmarks(file)
        #expect(bookmarks.map(\.title) == ["Toolbar news", "Old", "Deep", "Menu news", "Other", "Phone"])
        #expect(bookmarks.map(\.folder) == [[], ["Reading"], ["Reading", "Nested"], [], [], []])
        #expect(!bookmarks.contains { $0.title == "Tagged copy" })
    }

    @Test func findsProfilesFromINI() throws {
        let home = try TempFolder()
        defer { home.remove() }
        let root = try home.folder("Firefox")
        try home.write("""
        [Install308046B0AF4A39CB]
        Default=Profiles/bbbb.default-release
        Locked=1

        [Profile1]
        Name=default
        IsRelative=1
        Path=Profiles/aaaa.default
        Default=1

        [Profile0]
        Name=default-release
        IsRelative=1
        Path=Profiles/bbbb.default-release

        [Profile2]
        Name=empty
        IsRelative=1
        Path=Profiles/cccc.empty

        [General]
        StartWithLastProfile=1
        Version=2
        """, to: "Firefox/profiles.ini")
        try Self.makePlaces(at: root.appendingPathComponent("Profiles/aaaa.default/places.sqlite"))
        try Self.makePlaces(at: root.appendingPathComponent("Profiles/bbbb.default-release/places.sqlite"))
        try home.folder("Firefox/Profiles/cccc.empty")
        try Self.makePlaces(at: root.appendingPathComponent("Profiles/dddd.unlisted/places.sqlite"))

        let profiles = FirefoxProfiles.find(in: root)
        #expect(profiles.map(\.name) == ["default-release", "default", "unlisted"])
        #expect(profiles[0].folder.lastPathComponent == "bbbb.default-release")
    }
}
