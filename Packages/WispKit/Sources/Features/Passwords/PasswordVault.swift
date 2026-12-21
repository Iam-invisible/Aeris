import BrowserCore
import CryptoKit
import Foundation
import os

/// Everything the password vault holds.
public struct VaultContents: Codable, Equatable, Sendable {
    public var logins: [SavedLogin] = []
    /// Sites (`LoginSite.site`) where the user chose "Never" when asked to save.
    public var neverSaveSites: Set<String> = []

    public init(logins: [SavedLogin] = [], neverSaveSites: Set<String> = []) {
        self.logins = logins
        self.neverSaveSites = neverSaveSites
    }
}

/// Saved passwords on disk: one file, encrypted as a whole with AES-GCM. The 256-bit key lives in the Mac's
/// Keychain (`VaultKey`), not next to the file, so a copy of the file alone (a backup, a synced folder) is
/// unreadable. See DECISIONS.md "Passwords".
public struct PasswordVault: Sendable {
    public enum Failure: Error, Equatable {
        /// The file isn't a vault, or the key doesn't open it (the Keychain item was replaced).
        case unreadable
    }

    public let fileURL: URL
    private let key: @Sendable () throws -> SymmetricKey

    /// "WISPPW1" + a format byte, so a future format can be told apart.
    private static let magic = Data("WISPPW1".utf8) + Data([1])

    public init(fileURL: URL, key: @escaping @Sendable () throws -> SymmetricKey) {
        self.fileURL = fileURL
        self.key = key
    }

    /// The app's vault: ~/Library/Application Support/Wisp/Passwords.vault with its key in the Keychain.
    public static func standard() -> PasswordVault {
        PasswordVault(fileURL: Brand.applicationSupportURL.appendingPathComponent("Passwords.vault"),
                      key: { try keyCache.key { try VaultKey.keychain() } })
    }

    /// The Keychain is read once per launch: every read can show macOS's "wants to use the Keychain" prompt
    /// (after each rebuild of an ad-hoc signed app, until the user picks Always Allow).
    private static let keyCache = KeyCache()

    public var exists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    /// Reads and decrypts the vault; an empty vault when there's no file yet.
    public func load() throws -> VaultContents {
        guard let data = try? Data(contentsOf: fileURL) else { return VaultContents() }
        guard data.count > Self.magic.count, data.prefix(Self.magic.count) == Self.magic else { throw Failure.unreadable }
        do {
            let box = try AES.GCM.SealedBox(combined: data.dropFirst(Self.magic.count))
            let plain = try AES.GCM.open(box, using: try key())
            return try JSONDecoder.vault.decode(VaultContents.self, from: plain)
        } catch let error as VaultKey.Failure {
            throw error
        } catch {
            throw Failure.unreadable
        }
    }

    /// Encrypts and writes the vault atomically, readable only by the user.
    public func save(_ contents: VaultContents) throws {
        let plain = try JSONEncoder.vault.encode(contents)
        guard let sealed = try AES.GCM.seal(plain, using: try key()).combined else { throw Failure.unreadable }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (Self.magic + sealed).write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}

/// Holds the vault key after the first successful read. A failed read isn't kept, so the next use asks again.
private final class KeyCache: Sendable {
    private let stored = OSAllocatedUnfairLock<SymmetricKey?>(initialState: nil)

    func key(_ read: () throws -> SymmetricKey) throws -> SymmetricKey {
        if let key = stored.withLock({ $0 }) { return key }
        let key = try read()
        stored.withLock { $0 = key }
        return key
    }
}

private extension JSONEncoder {
    static var vault: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }
}

private extension JSONDecoder {
    static var vault: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
