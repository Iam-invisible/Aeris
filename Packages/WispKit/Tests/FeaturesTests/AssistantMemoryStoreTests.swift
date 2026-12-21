import BrowserCore
import Foundation
import Testing
@testable import Assistant

/// Memory about you on disk: kept between launches, readable only by the user, gone when emptied, and the
/// chat's memory commands. The model isn't called.
@MainActor
@Suite("Assistant memory store")
struct AssistantMemoryStoreTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("wisp-memory-\(UUID().uuidString)/assistant-memory.json")
    }

    @Test func keepsFactsBetweenLaunchesAndDeletesTheFileWhenEmpty() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = AssistantMemoryStore(fileURL: url)
        #expect(store.add("I'm learning Spanish", source: .told)?.text == "You're learning Spanish")
        #expect(store.add("my bank password is 1234", source: .told) == nil)
        store.flush()
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        let reopened = AssistantMemoryStore(fileURL: url)
        #expect(reopened.facts.map(\.text) == ["You're learning Spanish"])
        #expect(reopened.promptBlock == "- The user is learning Spanish")
        reopened.removeAll()
        reopened.flush()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func anUnreadableFileIsLeftAlone() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        let store = AssistantMemoryStore(fileURL: url)
        #expect(store.problem != nil)
        store.add("I'm a teacher", source: .told)
        store.flush()
        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
    }

    @Test func memoryCommandsInAChatDontNeedTheModel() {
        let chat = AssistantChat(page: nil)
        chat.send("remember that I'm a nurse")
        #expect(chat.messages.map(\.role) == [.user, .assistant]) // memory is off: kept for this chat only
        #expect(chat.messages.last?.text.contains("Settings ▸ Tools") == true)
        #expect(!chat.isResponding)
    }
}
