import CryptoKit
import Foundation
import Testing
@testable import BrowserCore
@testable import Passwords

/// The encrypted vault file and the password manager's editing and import, with a key made in the test
/// (the Keychain is never touched).
@MainActor
@Suite("Password vault")
struct PasswordVaultTests {
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("wisp-vault-\(UUID().uuidString)")
            .appendingPathComponent("Passwords.vault")
    }

    private func vault(_ url: URL, key: SymmetricKey) -> PasswordVault {
        PasswordVault(fileURL: url, key: { key })
    }

    @Test func roundTripsAndIsEncrypted() throws {
        let url = tempURL()
        let key = SymmetricKey(size: .bits256)
        let login = SavedLogin(host: "Example.com", username: "someone", password: "Distinctive-Secret-42",
                               notes: "a note", otpAuth: "otpauth://totp/x?secret=JBSWY3DPEHPK3PXP",
                               created: Date(timeIntervalSince1970: 1_700_000_000))
        let contents = VaultContents(logins: [login], neverSaveSites: ["bank.example"])
        try vault(url, key: key).save(contents)

        #expect(try vault(url, key: key).load() == contents)
        let raw = try Data(contentsOf: url)
        #expect(raw.prefix(7) == Data("WISPPW1".utf8))
        #expect(raw.range(of: Data("Distinctive-Secret-42".utf8)) == nil)
        #expect(raw.range(of: Data("someone".utf8)) == nil)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test func missingFileIsEmpty() throws {
        #expect(try vault(tempURL(), key: SymmetricKey(size: .bits256)).load() == VaultContents())
    }

    @Test func wrongKeyOrGarbageIsUnreadable() throws {
        let url = tempURL()
        try vault(url, key: SymmetricKey(size: .bits256)).save(VaultContents(logins: [
            SavedLogin(host: "example.com", username: "a", password: "b"),
        ]))
        #expect(throws: PasswordVault.Failure.unreadable) {
            try vault(url, key: SymmetricKey(size: .bits256)).load()
        }
        try Data("not a vault at all".utf8).write(to: url)
        #expect(throws: PasswordVault.Failure.unreadable) {
            try vault(url, key: SymmetricKey(size: .bits256)).load()
        }
    }

    @Test func managerSavesEditsAndDeletes() async throws {
        let url = tempURL()
        let key = SymmetricKey(size: .bits256)
        let manager = PasswordManager(vault: vault(url, key: key))
        var login = SavedLogin(host: "Example.com", username: "someone", password: "first-Pass-1")
        await manager.save(login)
        #expect(manager.logins.map(\.host) == ["example.com"])
        login.password = "second-Pass-2"
        await manager.save(login)
        #expect(manager.logins.count == 1)
        #expect(manager.logins.first?.password == "second-Pass-2")
        manager.flush()

        let reopened = PasswordManager(vault: vault(url, key: key))
        await reopened.load()
        #expect(reopened.logins.first?.password == "second-Pass-2")
        await reopened.delete([login.id])
        reopened.flush()
        #expect(try vault(url, key: key).load().logins.isEmpty)
    }

    @Test func importMergesByHostAndUsername() async throws {
        let manager = PasswordManager(vault: vault(tempURL(), key: SymmetricKey(size: .bits256)))
        await manager.save(SavedLogin(host: "example.com", username: "someone", password: "old-Pass-1"))
        await manager.save(SavedLogin(host: "example.org", username: "other", password: "same-Pass-2"))
        let csv = """
            name,url,username,password,note
            example.com,https://example.com/,someone,new-Pass-1,
            example.org,https://example.org/,other,same-Pass-2,
            example.net,https://example.net/,third,fresh-Pass-3,
            """
        let summary = try await manager.importCSV(csv)
        #expect(summary.added == 1)
        #expect(summary.updated == 1)
        #expect(summary.unchanged == 1)
        #expect(manager.logins.count == 3)
        #expect(manager.logins.first { $0.host == "example.com" }?.password == "new-Pass-1")
    }

    @Test func unreadableVaultReportsAProblemAndKeepsTheFile() async throws {
        let url = tempURL()
        try vault(url, key: SymmetricKey(size: .bits256)).save(VaultContents(logins: [
            SavedLogin(host: "example.com", username: "a", password: "b"),
        ]))
        let before = try Data(contentsOf: url)
        let manager = PasswordManager(vault: vault(url, key: SymmetricKey(size: .bits256)))
        await manager.save(SavedLogin(host: "example.net", username: "c", password: "d"))
        manager.flush()
        #expect(!manager.isLoaded)
        #expect(manager.problem != nil)
        #expect(try Data(contentsOf: url) == before)
    }
}
