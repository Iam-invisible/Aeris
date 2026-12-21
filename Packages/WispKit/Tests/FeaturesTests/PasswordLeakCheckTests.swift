import CryptoKit
import Foundation
import Testing
@testable import BrowserCore
@testable import Passwords

/// The leaked-password check with a stand-in for Have I Been Pwned: only hash prefixes are asked for, matches
/// are found on the Mac, and a failed lookup never reads as "nothing leaked".
@MainActor
@Suite("Leaked password check")
struct PasswordLeakCheckTests {
    /// What the stand-in service was asked for.
    actor Requests {
        var urls: [URL] = []
        func add(_ url: URL) { urls.append(url) }
    }

    /// "password" is the best-known leaked password; its SHA-1 starts 5BAA6.
    nonisolated static let passwordSuffix = "1E4C9B93F3F0682250B6CF8331B7EE68FD8"

    private func fakeService(_ requests: Requests, failing: Bool = false) -> PasswordLeakCheck.Fetch {
        { url in
            await requests.add(url)
            if failing { throw URLError(.notConnectedToInternet) }
            guard url.lastPathComponent == "5BAA6" else { return "0018A45C4D1DEF81644B54AB7F969B88D65:0\n" }
            return "0018A45C4D1DEF81644B54AB7F969B88D65:3\n\(Self.passwordSuffix):9545824\n"
        }
    }

    @Test func hashesLikeTheService() {
        #expect(PasswordLeakCheck.hash("password") == "5BAA6" + Self.passwordSuffix)
    }

    @Test func sendsOnlyPrefixesAndMatchesHere() async throws {
        let requests = Requests()
        let leaked = PasswordLeakCheck.hash("password")
        let safe = PasswordLeakCheck.hash("correct horse battery staple 1897")
        let result = try await PasswordLeakCheck.leaked([leaked, safe], fetch: fakeService(requests))
        #expect(result == [leaked: 9_545_824])
        let asked = await requests.urls.map(\.lastPathComponent).sorted()
        #expect(asked == [String(safe.prefix(5)), "5BAA6"].sorted())
        // Neither the password nor more than five characters of its hash went out.
        for url in await requests.urls {
            #expect(url.lastPathComponent.count == 5)
            #expect(url.path() == "/range/\(url.lastPathComponent)")
            #expect(!url.absoluteString.contains(String(leaked.dropFirst(5))))
        }
    }

    @Test func managerMarksLeakedLoginsAndForgetsChangedOnes() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-leak-\(UUID().uuidString)/Passwords.vault")
        let key = SymmetricKey(size: .bits256)
        let manager = PasswordManager(vault: PasswordVault(fileURL: url, key: { key }))
        let requests = Requests()
        manager.leakFetch = fakeService(requests)
        var leaked = SavedLogin(host: "old.example", username: "me", password: "password")
        let fine = SavedLogin(host: "new.example", username: "me", password: "a-long-and-unusual-passphrase-77")
        await manager.save(leaked)
        await manager.save(fine)
        #expect(manager.timesLeaked(leaked) == nil)

        await manager.checkForLeaks()
        guard case .checked = manager.leakCheck else { Issue.record("not checked: \(manager.leakCheck)"); return }
        #expect(manager.timesLeaked(leaked) == 9_545_824)
        #expect(manager.timesLeaked(fine) == nil)
        #expect(manager.loginsChangedSinceLeakCheck == 0)

        // Changed since the check: not leaked any more, but not called safe either.
        leaked.password = "a-new-unusual-passphrase-12"
        await manager.save(leaked)
        let changed = try #require(manager.logins.first { $0.id == leaked.id })
        #expect(manager.timesLeaked(changed) == nil)
        #expect(manager.loginsChangedSinceLeakCheck == 1)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func aFailedLookupIsAFailure() async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-leak-\(UUID().uuidString)/Passwords.vault")
        let key = SymmetricKey(size: .bits256)
        let manager = PasswordManager(vault: PasswordVault(fileURL: url, key: { key }))
        manager.leakFetch = fakeService(Requests(), failing: true)
        await manager.save(SavedLogin(host: "old.example", username: "me", password: "password"))
        await manager.checkForLeaks()
        #expect(manager.leakCheck == .failed)
        #expect(manager.timesLeaked(manager.logins[0]) == nil)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
