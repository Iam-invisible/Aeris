import Foundation

/// How long an unpinned tab may go unused before Wisp archives (closes) it, like Arc.
public enum AutoArchiveTimeout: String, Codable, CaseIterable, Sendable, Identifiable {
    case never, twelveHours, oneDay, oneWeek, thirtyDays

    public var id: String { rawValue }

    public var interval: TimeInterval? {
        switch self {
        case .never: nil
        case .twelveHours: 12 * 3600
        case .oneDay: 24 * 3600
        case .oneWeek: 7 * 24 * 3600
        case .thirtyDays: 30 * 24 * 3600
        }
    }

    public var displayName: String {
        switch self {
        case .never: "Never"
        case .twelveHours: "After 12 hours"
        case .oneDay: "After 1 day"
        case .oneWeek: "After 1 week"
        case .thirtyDays: "After 30 days"
        }
    }
}

/// A tab as the archive policy sees it.
public struct ArchiveCandidate: Sendable, Equatable {
    public var id: UUID
    public var lastActive: Date
    public var isPinned: Bool
    /// The selected tab of its Space (shown, or what you'll see when you go back to that Space).
    public var isSelected: Bool

    public init(id: UUID, lastActive: Date, isPinned: Bool, isSelected: Bool) {
        self.id = id
        self.lastActive = lastActive
        self.isPinned = isPinned
        self.isSelected = isSelected
    }
}

/// Which tabs to archive. Pure, so it's tested without windows. Pinned tabs and each Space's selected tab
/// are never archived; busy pages (audio, calls, unsent text) are filtered out by the caller.
public enum AutoArchivePolicy {
    public static func tabsToArchive(_ candidates: [ArchiveCandidate], now: Date,
                                     timeout: AutoArchiveTimeout) -> [UUID] {
        guard let interval = timeout.interval else { return [] }
        return candidates
            .filter { !$0.isPinned && !$0.isSelected && now.timeIntervalSince($0.lastActive) >= interval }
            .map(\.id)
    }
}

/// A tab that was archived, kept so it can be found and reopened from Archived Tabs.
public struct ArchivedTab: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var url: URL
    public var title: String
    public var spaceID: UUID?
    public var archivedAt: Date

    public init(id: UUID = UUID(), url: URL, title: String, spaceID: UUID?, archivedAt: Date) {
        self.id = id
        self.url = url
        self.title = title
        self.spaceID = spaceID
        self.archivedAt = archivedAt
    }
}

/// The list of archived tabs, newest first. Entries older than 30 days, and beyond the newest 500, drop off,
/// so the file stays small.
public struct TabArchive: Codable, Equatable, Sendable {
    public static let maxAge: TimeInterval = 30 * 24 * 3600
    public static let maxCount = 500

    public private(set) var entries: [ArchivedTab] = []

    public init(entries: [ArchivedTab] = []) {
        self.entries = entries
    }

    /// Adds tabs (newest first). The same address archived again replaces its older entry.
    public mutating func add(_ tabs: [ArchivedTab], now: Date = .now) {
        let urls = Set(tabs.map(\.url))
        entries = tabs + entries.filter { !urls.contains($0.url) }
        prune(now: now)
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func removeAll() {
        entries.removeAll()
    }

    public mutating func prune(now: Date) {
        entries = Array(entries.filter { now.timeIntervalSince($0.archivedAt) < Self.maxAge }.prefix(Self.maxCount))
    }

    /// Entries whose title or address contains every word of `query` (case-insensitive).
    public func matching(_ query: String) -> [ArchivedTab] {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in
            let haystack = (entry.title + " " + entry.url.absoluteString).lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }
}

/// Reads and writes the archive file atomically.
public struct TabArchiveFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() -> TabArchive {
        guard let data = try? Data(contentsOf: url) else { return TabArchive() }
        return (try? JSONDecoder().decode(TabArchive.self, from: data)) ?? TabArchive()
    }

    public func save(_ archive: TabArchive) throws {
        try JSONEncoder().encode(archive).write(to: url, options: .atomic)
    }
}
