import CryptoKit
import Foundation
@testable import PageMemory
import Testing

/// The typed-text vault must never make the main thread wait for the Keychain (a prompt there froze Wisp), and
/// text saved before the file is open must survive the file being opened.
@MainActor
@Suite("Typed text vault")
struct TypedTextVaultTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("wisp-typed-\(UUID().uuidString)")
            .appendingPathComponent("typed-text.sealed")
    }

    @Test func savingNeverWaitsForTheKeychain() async {
        // A Keychain that takes a second to answer, like one showing a prompt.
        let vault = TypedTextVault(fileURL: temporaryFile(), readKey: {
            Thread.sleep(forTimeInterval: 1)
            return SymmetricKey(size: .bits256)
        })
        let start = Date()
        vault.save(page: "example.com/form", field: "#message", label: "Message", text: "Hello")
        vault.remove(page: "example.com/other")
        #expect(Date().timeIntervalSince(start) < 0.2)
        let drafts = await vault.drafts(for: "example.com/form")
        #expect(drafts.map(\.text) == ["Hello"])
    }

    @Test func textSavedBeforeTheFileOpensIsKeptWithWhatWasInIt() async throws {
        let file = temporaryFile()
        let key = SymmetricKey(size: .bits256)
        let first = TypedTextVault(fileURL: file, readKey: { key })
        first.save(page: "example.com/a", field: "#one", label: "One", text: "From before")
        _ = await first.drafts(for: "example.com/a")
        // The save is written 1.5 s after the last change.
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: file.path) {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(FileManager.default.fileExists(atPath: file.path))

        let second = TypedTextVault(fileURL: file, readKey: { key })
        second.save(page: "example.com/b", field: "#two", label: "Two", text: "Typed just now")
        #expect(await second.drafts(for: "example.com/a").map(\.text) == ["From before"])
        #expect(await second.drafts(for: "example.com/b").map(\.text) == ["Typed just now"])
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    @Test func removingBeforeTheFileOpensRemovesFromTheFile() async throws {
        let file = temporaryFile()
        let key = SymmetricKey(size: .bits256)
        let first = TypedTextVault(fileURL: file, readKey: { key })
        first.save(page: "example.com/a", field: "#one", label: "One", text: "Sent already")
        _ = await first.drafts(for: "example.com/a")
        for _ in 0..<40 where !FileManager.default.fileExists(atPath: file.path) {
            try await Task.sleep(for: .milliseconds(100))
        }

        let second = TypedTextVault(fileURL: file, readKey: { key })
        second.remove(page: "example.com/a")
        #expect(await second.drafts(for: "example.com/a").isEmpty)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
}
