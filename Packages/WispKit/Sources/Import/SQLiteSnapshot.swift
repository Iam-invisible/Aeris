import Foundation
import SQLite3

/// Reads another browser's SQLite database through a private copy.
///
/// The browser may be running and holding locks, and Wisp must never write to another app's files, so the
/// database and its `-wal`/`-journal` side files are copied to a fresh temporary folder, the copy is opened
/// read-only, and the folder is deleted afterwards.
struct SQLiteSnapshot {
    enum Failure: Error {
        case sqlite(String)
    }

    private let db: OpaquePointer

    /// Runs `body` against a copy of `file`. Returns nil when the database doesn't exist.
    static func read<T>(_ file: URL, _ body: (SQLiteSnapshot) throws -> T) throws -> T? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) else { return nil }
        let folder = fm.temporaryDirectory.appendingPathComponent("WispImport-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: folder) }

        let copy = folder.appendingPathComponent(file.lastPathComponent)
        try fm.copyItem(at: file, to: copy)
        for suffix in ["-wal", "-journal"] {
            let side = URL(fileURLWithPath: file.path + suffix)
            if fm.fileExists(atPath: side.path) {
                try? fm.copyItem(at: side, to: URL(fileURLWithPath: copy.path + suffix))
            }
        }

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(copy.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
            sqlite3_close(handle)
            throw Failure.sqlite(message)
        }
        defer { sqlite3_close(handle) }
        return try body(SQLiteSnapshot(db: handle))
    }

    /// Calls `each` for every row `sql` returns.
    func rows(_ sql: String, _ each: (SQLiteRow) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            let message = String(cString: sqlite3_errmsg(db))
            sqlite3_finalize(statement)
            throw Failure.sqlite(message)
        }
        defer { sqlite3_finalize(statement) }
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return }
            guard step == SQLITE_ROW else { throw Failure.sqlite(String(cString: sqlite3_errmsg(db))) }
            try each(SQLiteRow(statement: statement))
        }
    }

    /// True when `table` has a column called `column` (browsers add and drop columns between versions).
    func hasColumn(_ column: String, in table: String) -> Bool {
        var found = false
        try? rows("PRAGMA table_info(\(table))") { row in
            if row.text(1)?.lowercased() == column.lowercased() { found = true }
        }
        return found
    }
}

/// One result row. Only valid inside the `rows` callback.
struct SQLiteRow {
    let statement: OpaquePointer

    func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
    func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
    func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
    func text(_ column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, column) else { return nil }
        return String(cString: pointer)
    }
}
