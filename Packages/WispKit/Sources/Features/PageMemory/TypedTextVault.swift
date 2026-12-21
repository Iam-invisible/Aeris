import BrowserCore
import CryptoKit
import Foundation
import LocalAuthentication
import Observation
import Security

/// Kept drafts of what you typed, encrypted on disk with a key in your Keychain, and never older than 24 hours.
///
/// Why encrypted: drafts can be anything (a message, a cover letter). The file is AES-GCM sealed with a 256-bit key
/// that only lives in the Keychain, so a copy of the file alone reads as noise. If the Keychain can't hand over the
/// key quietly (a rebuilt development copy of Wisp has a new signature), drafts are kept with a key that lasts until
/// Wisp quits instead.
///
/// Why the Keychain is only touched off the main thread: the login keychain can show its "wants to use your
/// confidential information" prompt even when asked not to, and `SecItemCopyMatching` waits for the answer. On the
/// main thread that froze the whole browser behind the prompt at the first page load (DECISIONS.md "The Keychain
/// is never read on the main thread"). Reading drafts is therefore async; saving and removing change memory at once
/// and are replayed on top of the file once it's open.
@MainActor
public final class TypedTextVault {
    private let fileURL: URL
    private var key: SymmetricKey?
    private var keyTask: Task<SymmetricKey, Never>?
    private var loaded = false
    private var loading: Task<Void, Never>?
    private var store = TypedTextDrafts()
    /// Saves and removals made before the file was opened, applied again on top of what it holds.
    private var changesBeforeLoad: [(inout TypedTextDrafts) -> Void] = []
    private var pendingSave: Task<Void, Never>?
    private let writes = DispatchQueue(label: "wisp.typedText.file", qos: .utility)
    /// Where the key comes from: the Keychain in the app, a fixed key in tests. Always called off the main thread.
    private let readKey: @Sendable () -> SymmetricKey?

    /// `readKey` is for tests; the app leaves it out and gets the Keychain.
    public init(fileURL: URL, readKey: (@Sendable () -> SymmetricKey?)? = nil) {
        self.fileURL = fileURL
        self.readKey = readKey ?? { TypedTextVault.keychainKey() }
    }

    public func save(page: String, field: String, label: String, text: String) {
        change { $0.save(page: page, field: field, label: label, text: text, at: .now) }
    }

    public func remove(page: String, fields: [String]? = nil) {
        change { $0.remove(page: page, fields: fields) }
    }

    /// The drafts kept for `page`, once the file is open (the first call opens it in the background).
    public func drafts(for page: String) async -> [TypedTextDraft] {
        await load()
        return store.drafts(for: page, now: .now)
    }

    /// Forgets everything kept, and deletes the file.
    public func removeAll() {
        store.removeAll()
        loaded = true
        loading?.cancel()
        loading = nil
        changesBeforeLoad = []
        pendingSave?.cancel()
        pendingSave = nil
        let url = fileURL
        writes.async { try? FileManager.default.removeItem(at: url) }
    }

    /// Writes pending changes now (at quit). Quitting can't wait for the Keychain, so this only writes when the
    /// file is open and the key is already in hand; otherwise the last 1.5 seconds of typing are lost.
    public func flush() {
        guard pendingSave != nil else { return }
        pendingSave?.cancel()
        pendingSave = nil
        guard loaded, let key else { return }
        store.prune(now: .now)
        let url = fileURL
        if store.isEmpty {
            writes.sync { try? FileManager.default.removeItem(at: url) }
        } else if let data = sealed(with: key) {
            writes.sync { Self.write(data, to: url) }
        }
    }

    // MARK: File

    private func change(_ apply: @escaping (inout TypedTextDrafts) -> Void) {
        apply(&store)
        if !loaded {
            changesBeforeLoad.append(apply)
            startLoading()
        }
        startFetchingKey()
        scheduleSave()
    }

    private func load() async {
        guard !loaded else { return }
        startLoading()
        await loading?.value
    }

    /// Reads the file, gets the key and decrypts, all off the main thread. Only once per launch.
    private func startLoading() {
        guard !loaded, loading == nil else { return }
        let url = fileURL
        loading = Task { [weak self] in
            let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: url) }.value
            // No file, no Keychain: the key is only read once there's something to open.
            var opened: TypedTextDrafts?
            if let data, let self {
                let key = await self.encryptionKey()
                opened = await Task.detached(priority: .userInitiated) { Self.open(data, with: key) }.value
            }
            guard !Task.isCancelled else { return }
            self?.finishLoading(opened)
        }
    }

    private func finishLoading(_ opened: TypedTextDrafts?) {
        guard !loaded else { return }
        loaded = true
        loading = nil
        if var opened {
            for apply in changesBeforeLoad { apply(&opened) }
            store = opened
        }
        changesBeforeLoad = []
        if store.prune(now: .now) { scheduleSave() }
    }

    private nonisolated static func open(_ data: Data, with key: SymmetricKey) -> TypedTextDrafts? {
        guard let box = try? AES.GCM.SealedBox(combined: data), let plain = try? AES.GCM.open(box, using: key) else {
            return nil
        }
        return try? JSONDecoder().decode(TypedTextDrafts.self, from: plain)
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            // Writing before the file is open would replace the drafts in it with only the new ones.
            await self.load()
            let key = await self.encryptionKey()
            guard !Task.isCancelled else { return }
            self.pendingSave = nil
            self.store.prune(now: .now)
            let url = self.fileURL
            if self.store.isEmpty {
                self.writes.async { try? FileManager.default.removeItem(at: url) }
            } else if let data = self.sealed(with: key) {
                self.writes.async { Self.write(data, to: url) }
            }
        }
    }

    private func sealed(with key: SymmetricKey) -> Data? {
        guard let plain = try? JSONEncoder().encode(store) else { return nil }
        return try? AES.GCM.seal(plain, using: key).combined
    }

    private nonisolated static func write(_ data: Data, to url: URL) {
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard manager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        if manager.fileExists(atPath: url.path) {
            _ = try? manager.replaceItemAt(url, withItemAt: temporary)
        } else {
            try? manager.moveItem(at: temporary, to: url)
        }
    }

    // MARK: Key

    /// The key, read from the Keychain in the background the first time it's needed.
    private func encryptionKey() async -> SymmetricKey {
        if let key { return key }
        startFetchingKey()
        let made = await keyTask!.value
        key = made
        return made
    }

    private func startFetchingKey() {
        guard key == nil, keyTask == nil else { return }
        let read = readKey
        keyTask = Task { [weak self] in
            let made = await Task.detached(priority: .userInitiated) { read() ?? SymmetricKey(size: .bits256) }.value
            self?.key = made // in hand for `flush()` at quit
            return made
        }
    }

    private nonisolated static let service = "Wisp Typed Text"
    private nonisolated static let account = "draft key"

    /// The key from the Keychain, made on first use. Nil if the Keychain won't give it. Blocks (the login
    /// keychain may still show a prompt and wait for it), so it's only ever called off the main thread.
    private nonisolated static func keychainKey() -> SymmetricKey? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        // Ask for no prompt, and use a key for this session only if the key can't be had quietly. This only
        // holds in the data protection keychain: the login keychain still asks an app whose signature changed,
        // which is why `scripts/build.sh` signs builds with a certificate (see DECISIONS.md).
        let context = LAContext()
        context.interactionNotAllowed = true
        query[kSecUseAuthenticationContext as String] = context
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound else { return nil }
        let key = SymmetricKey(size: .bits256)
        var item = baseQuery
        item[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        item[kSecAttrLabel as String] = "\(Brand.name) Typed Text"
        item[kSecAttrDescription as String] = "Encrypts text \(Brand.name) keeps for you for 24 hours"
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess ? key : nil
    }

    private nonisolated static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
