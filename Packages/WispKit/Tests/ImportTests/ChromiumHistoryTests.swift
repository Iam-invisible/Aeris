import Foundation
import SQLite3
import Testing
@testable import Import

@Suite("Chromium history")
struct ChromiumHistoryTests {
    static func makeHistory(at file: URL, hiddenColumn: Bool = true) throws {
        let hidden = hiddenColumn ? ", hidden INTEGER DEFAULT 0 NOT NULL" : ""
        let hiddenValue = { (value: Int) in hiddenColumn ? ", \(value)" : "" }
        try makeSQLite(at: file, """
        CREATE TABLE urls(id INTEGER PRIMARY KEY, url LONGVARCHAR, title LONGVARCHAR, visit_count INTEGER DEFAULT 0 NOT NULL,
          typed_count INTEGER DEFAULT 0 NOT NULL, last_visit_time INTEGER NOT NULL\(hidden));
        INSERT INTO urls VALUES (1, 'https://old.example/', 'Old', 3, 1, \(Stamp.chromium(1_600_000_000))\(hiddenValue(0)));
        INSERT INTO urls VALUES (2, 'https://new.example/', 'New', 9, 4, \(Stamp.chromium(1_700_000_000))\(hiddenValue(0)));
        INSERT INTO urls VALUES (3, 'chrome://history/', 'History', 1, 0, \(Stamp.chromium(1_700_000_100))\(hiddenValue(0)));
        INSERT INTO urls VALUES (4, 'https://frame.example/', 'Frame', 1, 0, \(Stamp.chromium(1_700_000_200))\(hiddenValue(1)));
        INSERT INTO urls VALUES (5, 'https://never.example/', 'Never', 0, 0, 0\(hiddenValue(0)));
        INSERT INTO urls VALUES (6, 'http://middle.example/', NULL, 2, 0, \(Stamp.chromium(1_650_000_000))\(hiddenValue(0)));
        """)
    }

    @Test func readsNewestFirstWithRightDates() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History")
        try Self.makeHistory(at: file)

        let visits = try ChromiumHistoryReader.read(file, limit: 100)
        #expect(visits.map(\.url.host) == ["new.example", "middle.example", "old.example"])
        #expect(visits[0].lastVisit == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(visits[0].visitCount == 9)
        #expect(visits[0].typedCount == 4)
        #expect(visits[1].title == "")
        #expect(visits[2].lastVisit == Date(timeIntervalSince1970: 1_600_000_000))
    }

    @Test func capsToTheMostRecent() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History")
        try Self.makeHistory(at: file)
        let visits = try ChromiumHistoryReader.read(file, limit: 1)
        #expect(visits.map(\.title) == ["New"])
    }

    @Test func worksWithoutHiddenColumn() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History")
        try Self.makeHistory(at: file, hiddenColumn: false)
        let visits = try ChromiumHistoryReader.read(file, limit: 100)
        #expect(visits.count == 4)
    }

    @Test func missingDatabaseIsEmpty() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        #expect(try ChromiumHistoryReader.read(folder.url.appendingPathComponent("History"), limit: 10).isEmpty)
    }

    @Test func neverTouchesTheOriginalFolder() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History")
        try Self.makeHistory(at: file)
        try Data("journal".utf8).write(to: URL(fileURLWithPath: file.path + "-journal"))
        let before = try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted()
        let original = try Data(contentsOf: file)

        _ = try? ChromiumHistoryReader.read(file, limit: 100)

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).sorted() == before)
        #expect(try Data(contentsOf: file) == original)
    }

    @Test func readsUncheckpointedWAL() throws {
        let folder = try TempFolder()
        defer { folder.remove() }
        let file = folder.url.appendingPathComponent("History")
        // Keep a connection open in WAL mode so the newest row lives only in the -wal file.
        var db: OpaquePointer?
        #expect(sqlite3_open(file.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        sqlite3_exec(db, """
        PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0;
        CREATE TABLE urls(id INTEGER PRIMARY KEY, url TEXT, title TEXT, visit_count INTEGER, typed_count INTEGER,
          last_visit_time INTEGER, hidden INTEGER DEFAULT 0);
        INSERT INTO urls VALUES (1, 'https://wal.example/', 'WAL', 1, 0, \(Stamp.chromium(1_700_000_000)), 0);
        """, nil, nil, nil)
        #expect(FileManager.default.fileExists(atPath: file.path + "-wal"))

        let visits = try ChromiumHistoryReader.read(file, limit: 10)
        #expect(visits.map(\.title) == ["WAL"])
    }
}
