import Foundation
import SQLite3
@testable import Import

/// A fresh temporary folder per test, deleted when the test ends (`defer { folder.remove() }`).
struct TempFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WispImportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func remove() {
        // Restore permissions first in case a test locked a folder.
        let fm = FileManager.default
        if let paths = fm.enumerator(atPath: url.path) {
            for case let path as String in paths {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.appendingPathComponent(path).path)
            }
        }
        try? fm.removeItem(at: url)
    }

    /// Creates the folder (and parents) at `path` and returns it.
    @discardableResult
    func folder(_ path: String) throws -> URL {
        let folder = url.appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @discardableResult
    func write(_ text: String, to path: String) throws -> URL {
        try write(Data(text.utf8), to: path)
    }

    @discardableResult
    func write(_ data: Data, to path: String) throws -> URL {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        return file
    }
}

enum FixtureError: Error {
    case sqlite(String)
}

/// Builds a real SQLite file with the given SQL, the way another browser would have written it.
func makeSQLite(at file: URL, _ sql: String) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    var db: OpaquePointer?
    guard sqlite3_open(file.path, &db) == SQLITE_OK else { throw FixtureError.sqlite("open") }
    defer { sqlite3_close(db) }
    var error: UnsafeMutablePointer<CChar>?
    guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
        let message = error.map { String(cString: $0) } ?? "exec"
        sqlite3_free(error)
        throw FixtureError.sqlite(message)
    }
}

func plistData(_ object: Any) throws -> Data {
    try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
}

func jsonData(_ object: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
}

/// Converts a Unix time to the timestamp formats the browsers store.
enum Stamp {
    static func chromium(_ unix: Double) -> Int64 { Int64((unix + 11_644_473_600) * 1_000_000) }
    static func firefox(_ unix: Double) -> Int64 { Int64(unix * 1_000_000) }
    static func safari(_ unix: Double) -> Double { unix - 978_307_200 }
}

/// Assembles SNSS session files byte by byte, like Chromium's session service writes them.
struct SNSSBuilder {
    private(set) var bytes: [UInt8]

    init(version: UInt32 = 3) {
        bytes = Array("SNSS".utf8) + Self.le32(version)
    }

    var data: Data { Data(bytes) }

    mutating func command(_ id: UInt8, _ payload: [UInt8]) {
        let size = UInt16(payload.count + 1)
        bytes += [UInt8(size & 0xFF), UInt8(size >> 8), id] + payload
    }

    mutating func ints(_ id: UInt8, _ values: Int32...) {
        command(id, values.flatMap { Self.le32(UInt32(bitPattern: $0)) })
    }

    mutating func setTabWindow(window: Int32, tab: Int32) { ints(0, window, tab) }
    mutating func setTabIndex(tab: Int32, index: Int32) { ints(2, tab, index) }
    mutating func setSelectedNavigation(tab: Int32, index: Int32) { ints(7, tab, index) }
    mutating func setSelectedTab(window: Int32, index: Int32) { ints(8, window, index) }

    mutating func setPinned(tab: Int32, _ pinned: Bool) {
        command(12, Self.le32(UInt32(bitPattern: tab)) + [pinned ? 1 : 0, 0, 0, 0])
    }

    /// struct { int32 id; (4 bytes padding) int64 close_time; }
    mutating func tabClosed(_ tab: Int32) {
        command(16, Self.le32(UInt32(bitPattern: tab)) + [0, 0, 0, 0] + [UInt8](repeating: 7, count: 8))
    }

    mutating func windowClosed(_ window: Int32) {
        command(17, Self.le32(UInt32(bitPattern: window)) + [0, 0, 0, 0] + [UInt8](repeating: 7, count: 8))
    }

    mutating func navigation(tab: Int32, index: Int32, url: String, title: String) {
        var body = Self.le32(UInt32(bitPattern: tab)) + Self.le32(UInt32(bitPattern: index))
        body += Self.pickleString(url) + Self.pickleString16(title)
        body += Self.pickleString("page-state") + Self.le32(0)  // Extra fields the reader must ignore.
        command(6, Self.le32(UInt32(body.count)) + body)
    }

    static func le32(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 24 & 0xFF)]
    }

    static func pad(_ bytes: [UInt8]) -> [UInt8] {
        bytes + [UInt8](repeating: 0, count: (4 - bytes.count % 4) % 4)
    }

    static func pickleString(_ string: String) -> [UInt8] {
        let utf8 = Array(string.utf8)
        return le32(UInt32(utf8.count)) + pad(utf8)
    }

    static func pickleString16(_ string: String) -> [UInt8] {
        let units = Array(string.utf16)
        return le32(UInt32(units.count)) + pad(units.flatMap { [UInt8($0 & 0xFF), UInt8($0 >> 8)] })
    }
}
