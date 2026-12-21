import AppKit
import BrowserCore
import CryptoKit
import Foundation
import Testing
import WebKit
@testable import StockShell

@Suite struct ModFilesTests {
    private func fixture(root: URL) throws -> (ModFeed, StoreListing, Data) {
        let data = Data("true".utf8)
        let row: [String: Any] = ["id": "tool.test", "title": "Test", "symbol": "book", "tags": ["study"],
                                 "summary": "", "category": "Study", "bytes": data.count, "kind": "action",
                                 "sha256": SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()]
        let blob = try JSONSerialization.data(withJSONObject: ["source": root.absoluteString, "items": [row]])
        let feed = try ModFeed.load(blob)
        return (feed, try #require(feed.items.first), data)
    }

    @Test func realInstallCorruptionRepairAndUnlink() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let (feed, item, data) = try fixture(root: root)
        let directory = root.appending(path: "Mods")
        let files = ModFiles(root: directory, feed: feed)
        #expect(try await files.inventory().ready.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        try await files.commit(data, for: item)
        let fresh = ModFiles(root: directory, feed: feed)
        #expect(try await fresh.inventory().ready == [item.id])
        await #expect(throws: ModFeed.Failure.self) { try await fresh.commit(Data("fake".utf8), for: item) }
        #expect(try await fresh.verified(item) == data)
        let file = directory.appending(path: item.filename)
        try Data("fake".utf8).write(to: file)
        #expect(try await fresh.inventory().outdated == [item.id])
        try await fresh.commit(data, for: item)
        try await fresh.remove(item)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test func rejectsSymlinkedRoot() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let (feed, item, data) = try fixture(root: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let link = root.appending(path: "Mods")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
        let store = ModFiles(root: link, feed: feed)
        await #expect(throws: (any Error).self) { try await store.commit(data, for: item) }
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: item.filename).path))
    }

    #if DEBUG
    @Test @MainActor func pauseKeepsBytesAndRemovalClearsPreferences() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let (feed, item, data) = try fixture(root: root)
        try data.write(to: root.appending(path: item.filename))
        let directory = root.appending(path: "Mods")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let shelf = ModShelf(feed: feed, root: directory, defaults: defaults)
        await shelf.start()
        await shelf.change(item, .install)
        #expect(shelf.active(item))
        await shelf.change(item, .pause)
        #expect(!shelf.active(item))
        #expect(try await shelf.files.verified(item) == data)
        let restored = ModShelf(feed: feed, root: directory, defaults: defaults)
        await restored.start()
        #expect(restored.installed.contains(item.id) && !restored.active(item))
        await restored.change(item, .remove)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_MOD_TEST_FEED"] != nil))
    @MainActor func packageRoundTrip() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["WISP_MOD_TEST_FEED"])
        let feed = try ModFeed.load(Data(contentsOf: URL(filePath: path)))
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = ModFiles(root: root, feed: feed)
        #expect(feed.items.count >= 80)
        for item in feed.items {
            try await files.install(item)
            let bytes = try await files.verified(item)
            if item.kind == .native {
                let panel = try NativeTool.panel(item, data: bytes, page: nil, directory: root)
                _ = panel.view
                #expect(panel.isViewLoaded)
            }
            if item.kind == .rules {
                _ = try NativeTool.symbol(item, data: bytes, name: "WispCompileRulesV1")
            }
            try await files.remove(item)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }
    #endif
}
