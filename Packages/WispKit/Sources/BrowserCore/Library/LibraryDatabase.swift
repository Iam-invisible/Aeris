import Foundation
import SQLite3

/// History and bookmarks, stored in one SQLite file (`Library.sqlite`).
///
/// Uses the SQLite that ships with macOS/iOS (it includes FTS5), so there's no third-party dependency.
/// An actor serialises access, so writes never block the UI thread. History search uses an FTS5 index
/// with prefix indexes, so "gith" finds github.com in a few milliseconds even with 100k pages.
public actor LibraryDatabase {
    public enum DatabaseError: Error, CustomStringConvertible {
        case sqlite(code: Int32, message: String)
        public var description: String {
            switch self {
            case .sqlite(let code, let message): "SQLite error \(code): \(message)"
            }
        }
    }

    private var db: OpaquePointer?

    /// - Parameter url: file location, or `nil` for a throwaway in-memory database (tests, private use).
    public init(url: URL?) throws {
        var handle: OpaquePointer?
        let path = url?.path ?? ":memory:"
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
            sqlite3_close(handle)
            throw DatabaseError.sqlite(code: SQLITE_CANTOPEN, message: message)
        }
        db = handle
        try Self.migrate(handle)
    }

    // MARK: Schema

    private static let schemaVersion: Int32 = 3

    private static func migrate(_ db: OpaquePointer) throws {
        try exec(db, "PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA foreign_keys=ON;")
        let version = try queryInt(db, "PRAGMA user_version")
        guard version < schemaVersion else { return }
        if version < 1 { try createVersion1(db) }
        if version < 2 {
            // Version 2: bookmark folders (imported bookmarks keep theirs).
            try exec(db, """
            BEGIN;
            ALTER TABLE bookmarks ADD COLUMN folder TEXT NOT NULL DEFAULT '';
            PRAGMA user_version = 2;
            COMMIT;
            """)
        }
        if version < 3 {
            // Version 3: the words of pages you stayed on ("Where did I read that?"). Its own table, so clearing it
            // never touches history, and dropping the feature is one DROP TABLE.
            try exec(db, """
            BEGIN;
            CREATE VIRTUAL TABLE IF NOT EXISTS page_text USING fts5(
                url UNINDEXED, title, body, indexed UNINDEXED,
                tokenize = 'porter unicode61 remove_diacritics 2'
            );
            PRAGMA user_version = 3;
            COMMIT;
            """)
        }
    }

    private static func createVersion1(_ db: OpaquePointer) throws {
        try exec(db, """
        BEGIN;
        CREATE TABLE IF NOT EXISTS pages(
            id INTEGER PRIMARY KEY,
            url TEXT NOT NULL UNIQUE,
            host TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            visit_count INTEGER NOT NULL DEFAULT 0,
            typed_count INTEGER NOT NULL DEFAULT 0,
            last_visit REAL NOT NULL
        );
        CREATE INDEX IF NOT EXISTS pages_last_visit ON pages(last_visit DESC);
        CREATE VIRTUAL TABLE IF NOT EXISTS pages_fts USING fts5(
            title, url, content='pages', content_rowid='id',
            tokenize='unicode61 remove_diacritics 2', prefix='1 2 3'
        );
        CREATE TRIGGER IF NOT EXISTS pages_ai AFTER INSERT ON pages BEGIN
            INSERT INTO pages_fts(rowid, title, url) VALUES (new.id, new.title, new.url);
        END;
        CREATE TRIGGER IF NOT EXISTS pages_ad AFTER DELETE ON pages BEGIN
            INSERT INTO pages_fts(pages_fts, rowid, title, url) VALUES ('delete', old.id, old.title, old.url);
        END;
        CREATE TRIGGER IF NOT EXISTS pages_au AFTER UPDATE OF title, url ON pages BEGIN
            INSERT INTO pages_fts(pages_fts, rowid, title, url) VALUES ('delete', old.id, old.title, old.url);
            INSERT INTO pages_fts(rowid, title, url) VALUES (new.id, new.title, new.url);
        END;
        CREATE TABLE IF NOT EXISTS bookmarks(
            id INTEGER PRIMARY KEY,
            url TEXT NOT NULL UNIQUE,
            title TEXT NOT NULL DEFAULT '',
            is_favorite INTEGER NOT NULL DEFAULT 0,
            position REAL NOT NULL,
            created REAL NOT NULL
        );
        PRAGMA user_version = 1;
        COMMIT;
        """)
    }

    // MARK: History writes

    /// Records a visit (one row per URL; repeat visits bump the counts).
    public func recordVisit(url: URL, title: String, typed: Bool, at date: Date = .now) throws {
        let sql = """
        INSERT INTO pages(url, host, title, visit_count, typed_count, last_visit) VALUES (?1, ?2, ?3, 1, ?4, ?5)
        ON CONFLICT(url) DO UPDATE SET
            visit_count = visit_count + 1,
            typed_count = typed_count + excluded.typed_count,
            last_visit = excluded.last_visit,
            title = CASE WHEN excluded.title <> '' THEN excluded.title ELSE title END
        """
        try run(sql, .text(url.absoluteString), .text(Self.host(of: url)), .text(title),
                .int(typed ? 1 : 0), .double(date.timeIntervalSinceReferenceDate))
    }

    /// Bulk import (browser import, tests). Runs in one transaction.
    public func importVisits(_ entries: [(url: URL, title: String, visits: Int, typed: Int, lastVisit: Date)]) throws {
        try exec("BEGIN")
        do {
            for entry in entries {
                try run("""
                INSERT INTO pages(url, host, title, visit_count, typed_count, last_visit) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
                ON CONFLICT(url) DO UPDATE SET visit_count = visit_count + excluded.visit_count,
                    typed_count = typed_count + excluded.typed_count,
                    last_visit = MAX(last_visit, excluded.last_visit)
                """, .text(entry.url.absoluteString), .text(Self.host(of: entry.url)), .text(entry.title),
                    .int(entry.visits), .int(entry.typed), .double(entry.lastVisit.timeIntervalSinceReferenceDate))
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    public func updateTitle(url: URL, title: String) throws {
        guard !title.isEmpty else { return }
        try run("UPDATE pages SET title = ?2 WHERE url = ?1 AND title <> ?2", .text(url.absoluteString), .text(title))
    }

    public func deleteHistory(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        try exec("BEGIN")
        for id in ids {
            // A page removed from history takes its remembered words with it.
            try run("DELETE FROM page_text WHERE url IN (SELECT url FROM pages WHERE id = ?1)", .int64(id))
            try run("DELETE FROM pages WHERE id = ?1", .int64(id))
        }
        try exec("COMMIT")
    }

    /// The addresses of pages in history, for forgetting what else was kept about them.
    public func addresses(ids: [Int64]) throws -> Set<String> {
        var result = Set<String>()
        for id in ids {
            try each("SELECT url FROM pages WHERE id = ?1", .int64(id)) { stmt in
                if let text = sqlite3_column_text(stmt, 0) { result.insert(String(cString: text)) }
            }
        }
        return result
    }

    /// How many pages in history were visited at or after `since` (or in all, when `nil`): Clean up's count.
    public func historyCount(since: Date?) throws -> Int {
        guard let db else { return 0 }
        if let since {
            let stmt = try prepare("SELECT count(*) FROM pages WHERE last_visit >= ?1",
                                   [.double(since.timeIntervalSinceReferenceDate)])
            defer { sqlite3_finalize(stmt) }
            return sqlite3_step(stmt) == SQLITE_ROW ? Int(sqlite3_column_int64(stmt, 0)) : 0
        }
        return Int(try Self.queryInt(db, "SELECT count(*) FROM pages"))
    }

    #if !STOCK_WISP
    // MARK: Clean your soul

    /// When each page in history visited at or after `since` (all of them when nil) was last visited, newest first.
    public func historyVisitTimes(since: Date?) throws -> [Date] {
        var times: [Date] = []
        try each("SELECT last_visit FROM pages WHERE last_visit >= ?1 ORDER BY last_visit DESC",
                 .double(since?.timeIntervalSinceReferenceDate ?? -Double.greatestFiniteMagnitude)) { stmt in
            times.append(Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 0)))
        }
        return times
    }

    /// Hosts by how many visits they have in all of history, busiest first.
    public func busiestHosts(limit: Int) throws -> [(host: String, visits: Int)] {
        var result: [(host: String, visits: Int)] = []
        try each("""
        SELECT host, SUM(visit_count) AS visits FROM pages WHERE host <> '' GROUP BY host ORDER BY visits DESC LIMIT ?1
        """, .int(limit)) { stmt in
            result.append((Self.text(stmt, 0), Int(sqlite3_column_int64(stmt, 1))))
        }
        return result
    }

    /// Every page in history on `site` or its subdomains ("youtube.com" also finds "m.youtube.com"), with when it
    /// was last visited and how many visits it has.
    public func pages(onSite site: String) throws -> [(id: Int64, lastVisit: Date, visits: Int)] {
        let site = site.lowercased()
        var result: [(id: Int64, lastVisit: Date, visits: Int)] = []
        try each("SELECT id, last_visit, visit_count FROM pages WHERE host = ?1 OR host LIKE '%.' || ?1",
                 .text(site)) { stmt in
            result.append((sqlite3_column_int64(stmt, 0),
                           Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 1)),
                           Int(sqlite3_column_int64(stmt, 2))))
        }
        return result
    }

    /// Adds one visit for each wholesome page at its time ("Clean your soul").
    public func addWholesomeVisits(_ visits: [(page: WholesomePage, date: Date)]) throws {
        guard !visits.isEmpty else { return }
        try importVisits(visits.map { (url: $0.page.url, title: $0.page.title, visits: 1, typed: 0, lastVisit: $0.date) })
    }

    /// Clears history visited at or after `since` (or everything when `nil`), and the words of pages read then.
    #endif
    public func clearHistory(since: Date?) throws {
        if let since {
            try run("DELETE FROM pages WHERE last_visit >= ?1", .double(since.timeIntervalSinceReferenceDate))
            try run("DELETE FROM page_text WHERE indexed >= ?1", .double(since.timeIntervalSinceReferenceDate))
        } else {
            try exec("DELETE FROM pages; INSERT INTO pages_fts(pages_fts) VALUES('rebuild'); DELETE FROM page_text; VACUUM;")
        }
    }

    // MARK: Page text ("Where did I read that?")

    /// Keeps the words of a page you read (replacing an earlier copy of the same address). The oldest pages go once
    /// there are more than `PageTextPolicy.maximumPages`.
    public func indexPageText(url: URL, title: String, body: String, at date: Date = .now) throws {
        let address = url.absoluteString
        try exec("BEGIN")
        do {
            try run("DELETE FROM page_text WHERE url = ?1", .text(address))
            try run("INSERT INTO page_text(url, title, body, indexed) VALUES (?1, ?2, ?3, ?4)",
                    .text(address), .text(title), .text(body), .double(date.timeIntervalSinceReferenceDate))
            try run("""
            DELETE FROM page_text WHERE rowid IN (
                SELECT rowid FROM page_text ORDER BY indexed DESC LIMIT -1 OFFSET ?1)
            """, .int(PageTextPolicy.maximumPages))
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    /// Pages whose words match `text` (every word, by prefix), best first, with a snippet around the match.
    public func searchPageText(_ text: String, limit: Int = 5) throws -> [PageTextMatch] {
        guard let match = Self.ftsQuery(for: text) else { return [] }
        let stmt = try prepare("""
        SELECT url, title, snippet(page_text, 2, char(2), char(3), '…', 14), indexed
        FROM page_text WHERE page_text MATCH ?1
        ORDER BY bm25(page_text, 0.0, 3.0, 1.0, 0.0) LIMIT ?2
        """, [.text(match), .int(limit)])
        defer { sqlite3_finalize(stmt) }
        var results: [PageTextMatch] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let url = URL(string: Self.text(stmt, 0)) else { continue }
            results.append(PageTextMatch(url: url, title: Self.text(stmt, 1), snippet: Self.text(stmt, 2),
                                         indexed: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 3))))
        }
        return results
    }

    /// How many pages' words are kept.
    public func pageTextCount() throws -> Int {
        guard let db else { return 0 }
        return Int(try Self.queryInt(db, "SELECT count(*) FROM page_text"))
    }

    /// Forgets every page's words (the setting was turned off, or "Clear").
    public func clearPageText() throws {
        try exec("DELETE FROM page_text; INSERT INTO page_text(page_text) VALUES('optimize');")
    }

    // MARK: History reads

    /// Full-text prefix search over titles and URLs, ranked by `HistoryRanker`.
    public func searchHistory(_ text: String, limit: Int = 8, now: Date = .now) throws -> [HistoryEntry] {
        guard let match = Self.ftsQuery(for: text) else { return [] }
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        if trimmed.count == 1, let letter = trimmed.first, letter.isLetter || letter.isNumber {
            // One character almost always means "the start of a site". Ranking every full-text match
            // would touch most of the database, so walk history newest-first (indexed) and stop early.
            let rows = try query("""
            SELECT id, url, title, visit_count, typed_count, last_visit FROM pages
            WHERE host >= ?1 AND host < ?2 ORDER BY last_visit DESC LIMIT 200
            """, .text(trimmed), .text(trimmed + "\u{FFFF}"))
            return HistoryRanker.rank(rows, query: text, now: now, limit: limit)
        }
        let rows = try query("""
        SELECT p.id, p.url, p.title, p.visit_count, p.typed_count, p.last_visit
        FROM pages_fts JOIN pages p ON p.id = pages_fts.rowid
        WHERE pages_fts MATCH ?1
        ORDER BY bm25(pages_fts, 2.0, 1.0)
        LIMIT 300
        """, .text(match))
        return HistoryRanker.rank(rows, query: text, now: now, limit: limit)
    }

    #if !STOCK_WISP
    /// Search titles and URLs, then optionally the existing text index. Never creates a second history store.
    public func recall(_ request: HistoryRecall, related: [String], includeText: Bool) throws -> [HistoryEntry] {
        let start = (request.interval?.start ?? .distantPast).timeIntervalSinceReferenceDate
        let end = (request.interval?.end ?? .distantFuture).timeIntervalSinceReferenceDate
        if request.terms.isEmpty {
            guard request.interval != nil else { return [] }
            return try query("""
            SELECT id,url,title,visit_count,typed_count,last_visit FROM pages
            WHERE last_visit >= ?1 AND last_visit < ?2 ORDER BY last_visit DESC LIMIT 100
            """, .double(start), .double(end))
        }
        var seen = Set<Int64>()
        var result: [HistoryEntry] = []
        for terms in [request.terms, Array(related.prefix(3))] {
            let match = terms.compactMap { Self.ftsQuery(for: $0) }.joined(separator: " OR ")
            guard !match.isEmpty else { continue }
            for index in includeText ? ["pages_fts", "page_text"] : ["pages_fts"] {
                let join = index == "pages_fts" ? "p.id = pages_fts.rowid" : "p.url = page_text.url"
                let rows = try query("""
                SELECT p.id,p.url,p.title,p.visit_count,p.typed_count,p.last_visit
                FROM \(index) JOIN pages p ON \(join)
                WHERE \(index) MATCH ?1 AND p.last_visit >= ?2 AND p.last_visit < ?3
                ORDER BY rank, p.last_visit DESC LIMIT 100
                """, .text(match), .double(start), .double(end))
                result += rows.filter { seen.insert($0.id).inserted }
            }
        }
        return Array(result.prefix(100))
    }

    #endif
    /// Most recent pages, newest first (History window, History menu).
    public func recentHistory(limit: Int, before: Date? = nil) throws -> [HistoryEntry] {
        let cutoff = (before ?? .distantFuture).timeIntervalSinceReferenceDate
        return try query("""
        SELECT id, url, title, visit_count, typed_count, last_visit FROM pages
        WHERE last_visit < ?1 ORDER BY last_visit DESC LIMIT ?2
        """, .double(cutoff), .int(limit))
    }

    #if !STOCK_WISP
    /// The sites visited most in the last 90 days, one row per site with its most visited page
    /// (the start page's tiles). Uses the last-visit index, so it only reads recent pages.
    public func topSites(limit: Int, now: Date = .now) throws -> [VisitedSite] {
        let cutoff = now.addingTimeInterval(-90 * 86_400).timeIntervalSinceReferenceDate
        var result: [VisitedSite] = []
        // SQLite fills the bare url/title columns from the row that has MAX(visit_count).
        try each("""
        SELECT host, url, title, MAX(visit_count), SUM(visit_count) + 2 * SUM(typed_count) AS score, MAX(last_visit)
        FROM pages WHERE last_visit > ?1 GROUP BY host ORDER BY score DESC LIMIT ?2
        """, .double(cutoff), .int(limit)) { stmt in
            guard let url = URL(string: Self.text(stmt, 1)) else { return }
            result.append(VisitedSite(host: Self.text(stmt, 0), topURL: url, topTitle: Self.text(stmt, 2),
                                      score: Int(sqlite3_column_int64(stmt, 4)),
                                      lastVisit: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 5))))
        }
        return result
    }

    #endif
    public func historyCount() throws -> Int {
        guard let db else { return 0 }
        return Int(try Self.queryInt(db, "SELECT COUNT(*) FROM pages"))
    }

    // MARK: Bookmarks

    public func allBookmarks() throws -> [Bookmark] {
        var result: [Bookmark] = []
        try each("SELECT id, url, title, is_favorite, position, created, folder FROM bookmarks ORDER BY position") { stmt in
            guard let url = URL(string: Self.text(stmt, 1)) else { return }
            result.append(Bookmark(id: sqlite3_column_int64(stmt, 0), url: url, title: Self.text(stmt, 2),
                                   isFavorite: sqlite3_column_int(stmt, 3) != 0,
                                   position: sqlite3_column_double(stmt, 4),
                                   created: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 5)),
                                   folder: Self.folder(from: Self.text(stmt, 6))))
        }
        return result
    }

    /// Adds bookmarks from another browser after the existing ones, in order, keeping their folders.
    /// A URL that's already bookmarked is left as it is. Returns how many were added.
    @discardableResult
    public func importBookmarks(_ items: [(url: URL, title: String, folder: [String], isFavorite: Bool)]) throws -> Int {
        guard let db else { throw DatabaseError.sqlite(code: SQLITE_MISUSE, message: "closed") }
        let before = try Self.queryInt(db, "SELECT COUNT(*) FROM bookmarks")
        var position = Double(try Self.queryInt(db, "SELECT COALESCE(MAX(position), 0) + 1 FROM bookmarks"))
        let now = Date.now.timeIntervalSinceReferenceDate
        try exec("BEGIN")
        do {
            for item in items {
                try run("""
                INSERT INTO bookmarks(url, title, is_favorite, position, created, folder) VALUES (?1, ?2, ?3, ?4, ?5, ?6)
                ON CONFLICT(url) DO NOTHING
                """, .text(item.url.absoluteString), .text(item.title), .int(item.isFavorite ? 1 : 0), .double(position),
                    .double(now), .text(Self.folderText(item.folder)))
                position += 1
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
        return Int(try Self.queryInt(db, "SELECT COUNT(*) FROM bookmarks") - before)
    }

    /// Folder names are stored joined by the ASCII unit separator, which never appears in a real name.
    static func folderText(_ folder: [String]) -> String {
        folder.map { $0.replacingOccurrences(of: "\u{1F}", with: " ") }.joined(separator: "\u{1F}")
    }

    static func folder(from text: String) -> [String] {
        text.isEmpty ? [] : text.components(separatedBy: "\u{1F}")
    }

    /// Adds a bookmark at the end, or updates the title/favorite flag of an existing one with the same URL.
    @discardableResult
    public func upsertBookmark(url: URL, title: String, isFavorite: Bool) throws -> Bookmark {
        guard let db else { throw DatabaseError.sqlite(code: SQLITE_MISUSE, message: "closed") }
        let position = Double(try Self.queryInt(db, "SELECT COALESCE(MAX(position), 0) + 1 FROM bookmarks"))
        let now = Date.now
        try run("""
        INSERT INTO bookmarks(url, title, is_favorite, position, created) VALUES (?1, ?2, ?3, ?4, ?5)
        ON CONFLICT(url) DO UPDATE SET title = excluded.title, is_favorite = excluded.is_favorite
        """, .text(url.absoluteString), .text(title), .int(isFavorite ? 1 : 0), .double(position),
            .double(now.timeIntervalSinceReferenceDate))
        return try allBookmarks().first { $0.url == url }!
    }

    public func setBookmarkPosition(id: Int64, position: Double) throws {
        try run("UPDATE bookmarks SET position = ?2 WHERE id = ?1", .int64(id), .double(position))
    }

    public func deleteBookmark(id: Int64) throws {
        try run("DELETE FROM bookmarks WHERE id = ?1", .int64(id))
    }

    // MARK: Helpers

    static func host(of url: URL) -> String {
        var host = (url.host() ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// "git hub" → `"git"* "hub"*` (every word must match a prefix). Returns nil if nothing searchable.
    static func ftsQuery(for text: String) -> String? {
        let tokens = text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(8)
        guard !tokens.isEmpty else { return nil }
        return tokens.map { "\"\($0)\"*" }.joined(separator: " ")
    }

    enum Value {
        case text(String), int(Int), int64(Int64), double(Double)
    }

    private func exec(_ sql: String) throws {
        guard let db else { return }
        try Self.exec(db, sql)
    }

    private static func exec(_ db: OpaquePointer, _ sql: String) throws {
        var error: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
            let message = error.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(error)
            throw DatabaseError.sqlite(code: sqlite3_errcode(db), message: message)
        }
    }

    private static func queryInt(_ db: OpaquePointer, _ sql: String) throws -> Int32 {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DatabaseError.sqlite(code: sqlite3_errcode(db), message: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        return sqlite3_step(stmt) == SQLITE_ROW ? sqlite3_column_int(stmt, 0) : 0
    }

    private func prepare(_ sql: String, _ values: [Value]) throws -> OpaquePointer {
        guard let db else { throw DatabaseError.sqlite(code: SQLITE_MISUSE, message: "closed") }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw DatabaseError.sqlite(code: sqlite3_errcode(db), message: String(cString: sqlite3_errmsg(db)))
        }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .text(let s): sqlite3_bind_text(stmt, index, s, -1, transient)
            case .int(let i): sqlite3_bind_int64(stmt, index, Int64(i))
            case .int64(let i): sqlite3_bind_int64(stmt, index, i)
            case .double(let d): sqlite3_bind_double(stmt, index, d)
            }
        }
        return stmt
    }

    private func run(_ sql: String, _ values: Value...) throws {
        let stmt = try prepare(sql, values)
        defer { sqlite3_finalize(stmt) }
        let code = sqlite3_step(stmt)
        guard code == SQLITE_DONE || code == SQLITE_ROW else {
            throw DatabaseError.sqlite(code: code, message: String(cString: sqlite3_errmsg(db)))
        }
    }

    private func each(_ sql: String, _ values: Value..., row: (OpaquePointer) -> Void) throws {
        let stmt = try prepare(sql, values)
        defer { sqlite3_finalize(stmt) }
        while true {
            let code = sqlite3_step(stmt)
            if code == SQLITE_ROW { row(stmt); continue }
            if code == SQLITE_DONE { return }
            throw DatabaseError.sqlite(code: code, message: String(cString: sqlite3_errmsg(db)))
        }
    }

    private func query(_ sql: String, _ values: Value...) throws -> [HistoryEntry] {
        let stmt = try prepare(sql, values)
        defer { sqlite3_finalize(stmt) }
        var result: [HistoryEntry] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let url = URL(string: Self.text(stmt, 1)) else { continue }
            result.append(HistoryEntry(id: sqlite3_column_int64(stmt, 0), url: url, title: Self.text(stmt, 2),
                                       visitCount: Int(sqlite3_column_int(stmt, 3)),
                                       typedCount: Int(sqlite3_column_int(stmt, 4)),
                                       lastVisit: Date(timeIntervalSinceReferenceDate: sqlite3_column_double(stmt, 5))))
        }
        return result
    }

    private static func text(_ stmt: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(stmt, column).map { String(cString: $0) } ?? ""
    }
}
