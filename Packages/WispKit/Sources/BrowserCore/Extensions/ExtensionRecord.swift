import Foundation

/// One installed extension, as Wisp remembers it between launches: where it came from, which version is
/// on disk, whether it's on, and what the user allowed it to do. WebKit's runtime objects are rebuilt from
/// this at launch (Extensions module).
public struct ExtensionRecord: Codable, Hashable, Identifiable, Sendable {
    public enum Source: Codable, Hashable, Sendable {
        /// From the Chrome Web Store; updated from Google's update service.
        case webStore
        /// A folder on disk ("Load unpacked", for developers). Loaded from there, never copied or updated.
        case folder(URL)
    }

    /// The Chrome extension id for store extensions; "folder-<uuid>" for unpacked ones.
    public var id: String
    public var name: String
    public var version: String
    public var source: Source
    public var installedAt: Date
    public var isEnabled = true
    /// Runs in private windows too (off by default, like Chrome).
    public var allowsPrivateWindows = false
    /// Shown as its own button next to the address bar, not only in the extensions menu.
    public var isPinned = false
    /// What the user allowed: API permissions ("tabs", "storage") and site patterns ("https://*.github.com/*").
    public var grantedPermissions: [String] = []
    public var grantedSites: [String] = []
    /// What the user said no to, so the extension isn't asked about again.
    public var deniedPermissions: [String] = []
    public var deniedSites: [String] = []

    public init(id: String, name: String, version: String, source: Source, installedAt: Date = .now) {
        self.id = id
        self.name = name
        self.version = version
        self.source = source
        self.installedAt = installedAt
    }

    public var isFromWebStore: Bool { source == .webStore }
}

/// The installed extensions, in the order they were added.
public struct ExtensionRegistry: Codable, Equatable, Sendable {
    public private(set) var records: [ExtensionRecord] = []
    /// When the last check for store updates ran.
    public var lastUpdateCheck: Date?

    public init(records: [ExtensionRecord] = []) {
        self.records = records
    }

    public func record(_ id: String) -> ExtensionRecord? { records.first { $0.id == id } }

    /// Adds a new extension, or replaces the one with the same id (an update or a reinstall) while keeping
    /// the user's choices (on/off, pinned, private windows).
    public mutating func upsert(_ record: ExtensionRecord) {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else {
            records.append(record)
            return
        }
        var merged = record
        let old = records[index]
        merged.isEnabled = old.isEnabled
        merged.isPinned = old.isPinned
        merged.allowsPrivateWindows = old.allowsPrivateWindows
        merged.installedAt = old.installedAt
        records[index] = merged
    }

    public mutating func update(_ id: String, _ change: (inout ExtensionRecord) -> Void) {
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        change(&records[index])
    }

    public mutating func remove(_ id: String) {
        records.removeAll { $0.id == id }
    }

    /// Store extensions that are due for an update check (once a day).
    public func needsUpdateCheck(now: Date) -> Bool {
        guard records.contains(where: \.isFromWebStore) else { return false }
        guard let last = lastUpdateCheck else { return true }
        return now.timeIntervalSince(last) >= 24 * 3600
    }
}

/// Reads and writes `extensions.json` atomically.
public struct ExtensionRegistryFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func load() -> ExtensionRegistry {
        guard let data = try? Data(contentsOf: url) else { return ExtensionRegistry() }
        return (try? JSONDecoder().decode(ExtensionRegistry.self, from: data)) ?? ExtensionRegistry()
    }

    public func save(_ registry: ExtensionRegistry) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(registry).write(to: url, options: .atomic)
    }
}
