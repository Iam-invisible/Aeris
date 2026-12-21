import Foundation

/// The downloads list on disk: one small JSON file of `DownloadRecord`s. File names and source addresses are
/// personal, so the file is only readable by you (0600). Loading never fails: a missing or damaged file is an
/// empty list, and a single bad entry is skipped rather than losing the rest.
public struct DownloadsFile: Sendable {
    /// The most records kept, so the file (and the list) stays small.
    public static let limit = 500

    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// The saved records, in file order. Missing or corrupt file → [].
    public func load() -> [DownloadRecord] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let entries = try? decoder.decode([LossyRecord].self, from: data) else { return [] }
        return entries.compactMap(\.record)
    }

    /// Writes `records` atomically with owner-only permissions (0600), creating the folder if needed. The data
    /// goes to a 0600 temporary file first, so it's never readable by others, even for a moment.
    /// Saving an empty list removes the file.
    public func save(_ records: [DownloadRecord]) throws {
        let fileManager = FileManager.default
        if records.isEmpty {
            if fileManager.fileExists(atPath: url.path) { try fileManager.removeItem(at: url) }
            return
        }
        let folder = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(records)

        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fileManager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: temporary.path])
        }
        do {
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// Newest first (by `ended`), drops records older than `retention.maxAge`, `.untilQuit` → [], capped at `limit`.
    public static func pruned(_ records: [DownloadRecord], retention: DownloadsRetention, now: Date) -> [DownloadRecord] {
        if retention == .untilQuit { return [] }
        var kept = records
        if let maxAge = retention.maxAge {
            kept = kept.filter { now.timeIntervalSince($0.ended) <= maxAge }
        }
        // Stable for equal dates, so records that ended together keep their saved order.
        let sorted = kept.enumerated().sorted { a, b in
            a.element.ended != b.element.ended ? a.element.ended > b.element.ended : a.offset < b.offset
        }.map(\.element)
        return Array(sorted.prefix(limit))
    }
}

/// Decodes one entry without failing the whole array when that entry is damaged.
private struct LossyRecord: Decodable {
    let record: DownloadRecord?

    init(from decoder: any Decoder) throws {
        record = try? DownloadRecord(from: decoder)
    }
}
