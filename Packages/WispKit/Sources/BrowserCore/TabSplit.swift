import Foundation

/// Two tabs shown side by side (split view). Selecting either one shows both; the selected one is the
/// focused pane (its address is the one in the address bar).
public struct TabSplit: Codable, Hashable, Sendable {
    public var left: UUID
    public var right: UUID
    /// The left pane's share of the width.
    public var fraction: Double

    public static let minFraction = 0.2
    public static let maxFraction = 0.8

    public init(left: UUID, right: UUID, fraction: Double = 0.5) {
        self.left = left
        self.right = right
        self.fraction = min(max(fraction, Self.minFraction), Self.maxFraction)
    }

    public func contains(_ id: UUID) -> Bool { left == id || right == id }

    /// The other tab of the pair.
    public func partner(of id: UUID) -> UUID? {
        if id == left { return right }
        if id == right { return left }
        return nil
    }
}

/// One item in a tab list: a tab on its own, or a split pair drawn as one joined row.
public enum TabListEntry: Hashable, Sendable, Identifiable {
    case single(UUID)
    case pair(TabSplit)

    public var id: UUID {
        switch self {
        case .single(let id): id
        // The same for both pane orders, so swapping panes doesn't replace the row.
        case .pair(let split): split.left.uuidString < split.right.uuidString ? split.left : split.right
        }
    }

    /// The tab, or both tabs of the pair.
    public var tabIDs: [UUID] {
        switch self {
        case .single(let id): [id]
        case .pair(let split): [split.left, split.right]
        }
    }
}

extension TabSplit {
    /// Groups an ordered list of tab ids for display. A pair shows where its first tab is, left pane first,
    /// even if the two were dragged apart. A pair whose partner isn't in `ids` (for example, the other
    /// tab is pinned and this list is the unpinned one) shows as single tabs.
    public static func entries(for ids: [UUID], splits: [TabSplit]) -> [TabListEntry] {
        let present = Set(ids)
        var shown = Set<UUID>()
        var result: [TabListEntry] = []
        for id in ids where !shown.contains(id) {
            if let split = splits.first(where: { $0.contains(id) }),
               present.contains(split.left), present.contains(split.right) {
                result.append(.pair(split))
                shown.insert(split.left)
                shown.insert(split.right)
            } else {
                result.append(.single(id))
                shown.insert(id)
            }
        }
        return result
    }
}
