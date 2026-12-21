import Foundation
import Testing
@testable import BrowserCore

@Suite("Downloads file")
struct DownloadsFileTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func record(_ name: String, endedAgo seconds: TimeInterval, outcome: DownloadRecord.Outcome = .finished) -> DownloadRecord {
        DownloadRecord(filename: name, destination: URL(fileURLWithPath: "/tmp/\(name)"),
                       sourceURL: URL(string: "https://example.com/\(name)"),
                       started: now.addingTimeInterval(-seconds - 5), ended: now.addingTimeInterval(-seconds),
                       outcome: outcome, bytes: 1_024)
    }

    private func temporaryFile() -> (folder: URL, file: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-downloads-\(UUID().uuidString)")
        return (folder, folder.appendingPathComponent("nested/downloads.json"))
    }

    @Test func missingFileIsEmpty() {
        let (folder, url) = temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(DownloadsFile(url: url).load() == [])
    }

    @Test func roundTripsWithOwnerOnlyPermissions() throws {
        let (folder, url) = temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = DownloadsFile(url: url)
        let records = [
            record("a.pdf", endedAgo: 10),
            DownloadRecord(filename: "b.zip", destination: URL(fileURLWithPath: "/tmp/b.zip"), sourceURL: nil,
                           started: Date(timeIntervalSince1970: 1_700_000_000.25),
                           ended: Date(timeIntervalSince1970: 1_700_000_001.5), outcome: .failed,
                           failureReason: "The connection was lost.", bytes: 0),
        ]
        try file.save(records)
        #expect(file.load() == records)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)

        // Saving again replaces the file, stays private and leaves no temporary files.
        try file.save([records[1]])
        #expect(file.load() == [records[1]])
        let again = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(again == 0o600)
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path) == ["downloads.json"])
    }

    @Test func savingNothingRemovesTheFile() throws {
        let (folder, url) = temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = DownloadsFile(url: url)
        try file.save([])  // No file yet: still fine.
        try file.save([record("a.pdf", endedAgo: 1)])
        #expect(FileManager.default.fileExists(atPath: url.path))
        try file.save([])
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(file.load() == [])
    }

    @Test func corruptFileIsEmpty() throws {
        let (folder, url) = temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json {".utf8).write(to: url)
        #expect(DownloadsFile(url: url).load() == [])
        try Data(#"{"downloads": []}"#.utf8).write(to: url)
        #expect(DownloadsFile(url: url).load() == [])
    }

    @Test func badEntriesAreSkipped() throws {
        let (folder, url) = temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = DownloadsFile(url: url)
        let good = [record("a.pdf", endedAgo: 1), record("b.pdf", endedAgo: 2)]
        try file.save(good)
        // Splice a broken entry and a non-object between the two good ones.
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [Any])
        json.insert(["filename": "broken", "outcome": "exploded"], at: 1)
        json.insert(42, at: 1)
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        #expect(file.load() == good)
    }

    @Test func prunedSortsNewestFirstAndDropsOldOnes() {
        let records = [
            record("old.pdf", endedAgo: 3 * 86_400),
            record("new.pdf", endedAgo: 60),
            record("middle.pdf", endedAgo: 3_600),
        ]
        #expect(DownloadsFile.pruned(records, retention: .forever, now: now).map(\.filename)
            == ["new.pdf", "middle.pdf", "old.pdf"])
        #expect(DownloadsFile.pruned(records, retention: .oneDay, now: now).map(\.filename) == ["new.pdf", "middle.pdf"])
        #expect(DownloadsFile.pruned(records, retention: .oneWeek, now: now).count == 3)
        #expect(DownloadsFile.pruned(records, retention: .untilQuit, now: now) == [])
        // Exactly at the limit is kept.
        #expect(DownloadsFile.pruned([record("edge.pdf", endedAgo: 86_400)], retention: .oneDay, now: now).count == 1)
    }

    @Test func prunedCapsAtLimit() {
        let records = (0..<(DownloadsFile.limit + 20)).map { record("f\($0)", endedAgo: TimeInterval($0)) }
        let pruned = DownloadsFile.pruned(records.shuffled(), retention: .forever, now: now)
        #expect(pruned.count == DownloadsFile.limit)
        #expect(pruned.first?.filename == "f0")
        #expect(pruned.last?.filename == "f\(DownloadsFile.limit - 1)")
    }
}
