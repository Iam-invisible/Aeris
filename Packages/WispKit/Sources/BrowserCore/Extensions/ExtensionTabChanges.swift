import Foundation

/// What extensions can see of one tab, for spotting changes between two moments.
public struct ExtensionTabState: Equatable, Sendable {
    public var url: URL?
    public var title: String
    public var isLoading: Bool
    public var isPinned: Bool

    public init(url: URL?, title: String, isLoading: Bool, isPinned: Bool) {
        self.url = url
        self.title = title
        self.isLoading = isLoading
        self.isPinned = isPinned
    }
}

/// One window's tabs at a moment: their order, which one is active and their state.
public struct ExtensionWindowSnapshot: Equatable, Sendable {
    public var order: [UUID]
    public var active: UUID?
    public var tabs: [UUID: ExtensionTabState]

    public init(order: [UUID] = [], active: UUID? = nil, tabs: [UUID: ExtensionTabState] = [:]) {
        self.order = order
        self.active = active
        self.tabs = tabs
    }
}

/// The tab events extensions should hear about (`chrome.tabs.onCreated`, `onRemoved`, `onMoved`, `onUpdated`,
/// `onActivated`) between two snapshots of a window.
///
/// Wisp's window model doesn't send fine-grained events, so the app compares snapshots after each change.
/// Keeping that comparison here means it can be tested without WebKit.
public struct ExtensionTabChanges: Equatable, Sendable {
    public struct Properties: OptionSet, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let url = Properties(rawValue: 1 << 0)
        public static let title = Properties(rawValue: 1 << 1)
        public static let loading = Properties(rawValue: 1 << 2)
        public static let pinned = Properties(rawValue: 1 << 3)
    }

    public struct Move: Equatable, Sendable {
        public let id: UUID
        /// Its index in the old order.
        public let from: Int
    }

    public struct Change: Equatable, Sendable {
        public let id: UUID
        public let properties: Properties
    }

    public struct Activation: Equatable, Sendable {
        public let id: UUID
        public let previous: UUID?
    }

    public var closed: [UUID] = []
    public var opened: [UUID] = []
    public var moved: [Move] = []
    public var changed: [Change] = []
    public var activated: Activation?

    public var isEmpty: Bool { self == ExtensionTabChanges() }

    public static func between(_ old: ExtensionWindowSnapshot, _ new: ExtensionWindowSnapshot) -> ExtensionTabChanges {
        var changes = ExtensionTabChanges()
        let oldIDs = Set(old.order)
        let newIDs = Set(new.order)
        changes.closed = old.order.filter { !newIDs.contains($0) }
        changes.opened = new.order.filter { !oldIDs.contains($0) }

        // Tabs that stayed. The ones outside the longest run kept in the same relative order were moved;
        // a drag reports just the dragged tab, not every neighbor it shifted.
        let oldKept = old.order.filter(newIDs.contains)
        let newKept = new.order.filter(oldIDs.contains)
        if oldKept != newKept {
            let stayed = longestCommonSubsequence(oldKept, newKept)
            changes.moved = newKept.filter { !stayed.contains($0) }
                .map { Move(id: $0, from: old.order.firstIndex(of: $0) ?? 0) }
        }

        for id in newKept {
            guard let before = old.tabs[id], let after = new.tabs[id] else { continue }
            var properties: Properties = []
            if before.url != after.url { properties.insert(.url) }
            if before.title != after.title { properties.insert(.title) }
            if before.isLoading != after.isLoading { properties.insert(.loading) }
            if before.isPinned != after.isPinned { properties.insert(.pinned) }
            if !properties.isEmpty { changes.changed.append(Change(id: id, properties: properties)) }
        }

        if let active = new.active, active != old.active {
            // A closed tab can't be the "previous" one.
            changes.activated = Activation(id: active, previous: old.active.flatMap { newIDs.contains($0) ? $0 : nil })
        }
        return changes
    }

    /// Plain O(n·m) dynamic programming; windows have tens to hundreds of tabs.
    private static func longestCommonSubsequence(_ a: [UUID], _ b: [UUID]) -> Set<UUID> {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var result: Set<UUID> = []
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                result.insert(a[i])
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return result
    }
}
