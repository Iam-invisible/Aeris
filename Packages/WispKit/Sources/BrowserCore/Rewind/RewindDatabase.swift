import Foundation
import SQLite3

/// Rewind's moments, in their own file (`Rewind.sqlite`, readable only by you).
///
/// Why SQLite: the timeline needs every moment's date but only one moment's tabs, and most tabs are the same from one
/// moment to the next. Each page state is stored once and shared by all the moments it's in, so a month takes megabytes
/// and not gigabytes. An actor, so none of it runs on the main thread.
public actor RewindDatabase {
    public struct Failure: Error { public let message: String }

    /// The most the file may hold before the oldest moments go early.
    public static let sizeLimit = 100 * 1_048_576
    /// A state bigger than this (compressed) isn't kept; that tab comes back by its address.
    static let stateLimit = 512 * 1024

    private var db: OpaquePointer?
    private var lastThinned: Date?

    /// - Parameter url: nil keeps it in memory (tests).
    public init(url: URL?) throws {
        var handle: OpaquePointer?
        if let url, !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard sqlite3_open_v2(url?.path ?? ":memory:", &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let handle else {
            sqlite3_close(handle)
            throw Failure(message: "Can't open Rewind's file")
        }
        // secure_delete: cleared history mustn't stay readable in the file's free space.
        guard sqlite3_exec(handle, """
        PRAGMA auto_vacuum=INCREMENTAL; PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;
        PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON;
        CREATE TABLE IF NOT EXISTS moments(id INTEGER PRIMARY KEY AUTOINCREMENT, date REAL NOT NULL, tabs INTEGER NOT NULL, layout BLOB NOT NULL);
        CREATE INDEX IF NOT EXISTS moments_date ON moments(date);
        CREATE TABLE IF NOT EXISTS states(id INTEGER PRIMARY KEY, sum INTEGER NOT NULL, data BLOB NOT NULL);
        CREATE INDEX IF NOT EXISTS states_sum ON states(sum);
        CREATE TABLE IF NOT EXISTS uses(
            moment INTEGER NOT NULL REFERENCES moments(id) ON DELETE CASCADE,
            tab TEXT NOT NULL,
            state INTEGER NOT NULL REFERENCES states(id) ON DELETE CASCADE,
            PRIMARY KEY(moment, tab)) WITHOUT ROWID;
        CREATE INDEX IF NOT EXISTS uses_state ON uses(state);
        """, nil, nil, nil) == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(handle))
            sqlite3_close(handle)
            throw Failure(message: message)
        }
        db = handle
    }

    isolated deinit { sqlite3_close(db) }

    // MARK: Keeping

    @discardableResult
    public func add(_ moment: RewindMoment, keep: RewindKeep = .month) throws -> Int64 {
        var states: [(tab: UUID, data: Data)] = []
        var layout = moment
        layout.windows = moment.windows.map { window in
            window.mappingTabs { tab in
                var tab = tab
                if let state = tab.interactionState, !SavedPageState.isSensitive(tab.url), let cleaned = SavedPageState.cleaned(state),
                   let packed = Self.pack(cleaned), packed.count <= Self.stateLimit {
                    states.append((tab.id, packed))
                }
                tab.interactionState = nil
                return tab
            }
        }
        guard let data = Self.pack(try JSONEncoder().encode(layout)) else { throw Failure(message: "Can't compress") }
        let id = try transaction {
            try run("INSERT INTO moments(date, tabs, layout) VALUES (?, ?, ?)",
                    [.double(moment.date.timeIntervalSinceReferenceDate), .int(Int64(moment.tabs.count)), .blob(data)])
            let id = sqlite3_last_insert_rowid(db)
            for state in states {
                try run("INSERT OR REPLACE INTO uses(moment, tab, state) VALUES (?, ?, ?)",
                        [.int(id), .text(state.tab.uuidString), .int(try stateID(state.data))])
            }
            return id
        }
        if lastThinned.map({ moment.date.timeIntervalSince($0) > 3600 }) ?? true { try thin(now: moment.date, keep: keep) }
        return id
    }

    /// The stored copy of this state, added if it's new.
    private func stateID(_ data: Data) throws -> Int64 {
        // A quick sum finds candidates; the bytes decide.
        let sum = Int64(bitPattern: data.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 })
        var found: Int64?
        try each("SELECT id FROM states WHERE sum = ? AND data = ? LIMIT 1", [.int(sum), .blob(data)]) { found = sqlite3_column_int64($0, 0) }
        if let found { return found }
        try run("INSERT INTO states(sum, data) VALUES (?, ?)", [.int(sum), .blob(data)])
        return sqlite3_last_insert_rowid(db)
    }

    /// Drops moments past their time (`RewindPolicy`), then the oldest ones while the file is too big.
    public func thin(now: Date, keep: RewindKeep, sizeLimit: Int = RewindDatabase.sizeLimit) throws {
        lastThinned = now
        try drop(RewindPolicy.toDrop(marks(), now: now, keep: keep))
        while try size() > sizeLimit {
            let marks = try marks()
            guard marks.count > 1 else { return }
            try drop(marks.prefix(max(marks.count / 10, 1)).map(\.id))
        }
    }

    // MARK: Looking

    /// Every moment, oldest first.
    public func marks() throws -> [RewindMark] {
        var marks: [RewindMark] = []
        try each("SELECT id, date, tabs FROM moments ORDER BY date, id") {
            marks.append(RewindMark(id: sqlite3_column_int64($0, 0), date: Date(timeIntervalSinceReferenceDate: sqlite3_column_double($0, 1)),
                                    tabCount: Int(sqlite3_column_int64($0, 2))))
        }
        return marks
    }

    /// One moment. `withStates` adds each tab's back list and scroll position, which only going back needs.
    public func moment(_ id: Int64, withStates: Bool = false) throws -> RewindMoment? {
        var packed: Data?
        try each("SELECT layout FROM moments WHERE id = ?", [.int(id)]) { packed = Self.blob($0, 0) }
        guard let packed, let data = Self.unpack(packed) else { return nil }
        var moment = try JSONDecoder().decode(RewindMoment.self, from: data)
        guard withStates else { return moment }
        var states: [String: Data] = [:]
        try each("SELECT uses.tab, states.data FROM uses JOIN states ON states.id = uses.state WHERE uses.moment = ?", [.int(id)]) {
            states[String(cString: sqlite3_column_text($0, 0))] = Self.unpack(Self.blob($0, 1))
        }
        moment.windows = moment.windows.map { window in
            window.mappingTabs { tab in
                var tab = tab
                tab.interactionState = states[tab.id.uuidString]
                return tab
            }
        }
        return moment
    }

    /// Bytes in use.
    public func size() throws -> Int {
        var size = 0
        try each("SELECT (SELECT page_count FROM pragma_page_count) - (SELECT freelist_count FROM pragma_freelist_count), page_size FROM pragma_page_size") {
            size = Int(sqlite3_column_int64($0, 0) * sqlite3_column_int64($0, 1))
        }
        return size
    }

    // MARK: Forgetting

    public func removeAll() throws {
        try run("DELETE FROM moments")
        try run("DELETE FROM states")
        try shrink()
    }

    /// Forgets moments from `date` on ("Clear the last hour").
    public func forget(since date: Date) throws {
        var ids: [Int64] = []
        try each("SELECT id FROM moments WHERE date >= ?", [.double(date.timeIntervalSinceReferenceDate)]) { ids.append(sqlite3_column_int64($0, 0)) }
        try drop(ids)
        try shrink()
    }

    /// Takes pages out of every moment, and out of the back lists of the tabs that stay.
    /// - Parameters:
    ///   - addresses: exact pages (removed from History).
    ///   - sites: whole sites with their subdomains ("Clean your soul").
    public func forget(addresses: Set<String> = [], sites: [String] = []) throws {
        guard !addresses.isEmpty || !sites.isEmpty else { return }
        func matches(_ tab: TabSnapshot) -> Bool {
            guard let url = tab.url else { return false }
            if addresses.contains(url.absoluteString) { return true }
            guard let host = url.host()?.lowercased() else { return false }
            return sites.contains { host == $0 || host.hasSuffix("." + $0) }
        }
        for mark in try marks() {
            guard var moment = try moment(mark.id), moment.tabs.contains(where: matches) else { continue }
            moment.windows = moment.windows.map { $0.removingTabs(where: matches) }
            guard !moment.tabs.isEmpty, let data = Self.pack(try JSONEncoder().encode(moment)) else { try drop([mark.id]); continue }
            try run("UPDATE moments SET tabs = ?, layout = ? WHERE id = ?", [.int(Int64(moment.tabs.count)), .blob(data), .int(mark.id)])
        }
        // A state naming the page goes whole; its tab comes back by address. Taking too many is fine, missing one isn't.
        let names = (addresses.map { $0 } + sites).flatMap { [Data($0.utf8), $0.data(using: .utf16LittleEndian)!] }
        var states: [Int64] = []
        try each("SELECT id, data FROM states") { row in
            let state = Self.unpack(Self.blob(row, 1))
            if state.map({ state in names.contains { state.range(of: $0) != nil } }) ?? true { states.append(sqlite3_column_int64(row, 0)) }
        }
        try transaction { for id in states { try run("DELETE FROM states WHERE id = ?", [.int(id)]) } }
        try drop([])
        try shrink()
    }

    private func drop(_ ids: [Int64]) throws {
        try transaction {
            for id in ids { try run("DELETE FROM moments WHERE id = ?", [.int(id)]) }
            try run("DELETE FROM states WHERE id NOT IN (SELECT state FROM uses)")
        }
        try step("PRAGMA incremental_vacuum")
    }

    /// Gives the space back and empties the write-ahead log, where cleared pages would still be readable.
    private func shrink() throws {
        try step("PRAGMA incremental_vacuum")
        try step("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    // MARK: SQLite

    private enum Value { case int(Int64), double(Double), text(String), blob(Data) }

    private static func pack(_ data: Data) -> Data? { try? (data as NSData).compressed(using: .lzfse) as Data }
    private static func unpack(_ data: Data) -> Data? { try? (data as NSData).decompressed(using: .lzfse) as Data }

    private static func blob(_ row: OpaquePointer, _ column: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(row, column) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(row, column)))
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        try run("BEGIN")
        do {
            let result = try body()
            try run("COMMIT")
            return result
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }

    private func run(_ sql: String, _ values: [Value] = []) throws { try each(sql, values) { _ in } }
    private func step(_ sql: String) throws { try each(sql) { _ in } }

    private func each(_ sql: String, _ values: [Value] = [], row: (OpaquePointer) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw Failure(message: String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in values.enumerated() {
            let place = Int32(index + 1)
            switch value {
            case .int(let value): sqlite3_bind_int64(statement, place, value)
            case .double(let value): sqlite3_bind_double(statement, place, value)
            case .text(let value): sqlite3_bind_text(statement, place, value, -1, transient)
            case .blob(let value): _ = value.withUnsafeBytes { sqlite3_bind_blob(statement, place, $0.baseAddress, Int32($0.count), transient) }
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row(statement)
            case SQLITE_DONE: return
            default: throw Failure(message: String(cString: sqlite3_errmsg(db)))
            }
        }
    }
}

extension WindowSnapshot {
    func mappingTabs(_ change: (TabSnapshot) -> TabSnapshot) -> WindowSnapshot {
        var copy = self
        copy.tabs = tabs.map(change)
        copy.spaces = spaces?.map { part in
            var part = part
            part.tabs = part.tabs.map(change)
            return part
        }
        return copy
    }

    func removingTabs(where matches: (TabSnapshot) -> Bool) -> WindowSnapshot {
        var copy = self
        copy.tabs.removeAll(where: matches)
        copy.spaces = spaces?.map { part in
            var part = part
            part.tabs.removeAll(where: matches)
            return part
        }
        return copy
    }
}
