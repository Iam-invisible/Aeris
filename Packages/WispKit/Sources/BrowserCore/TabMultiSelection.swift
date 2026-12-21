import Foundation

/// Tabs picked with ⌘-click and ⇧-click, so one action (close, pin, move, add to a folder) can apply to all of
/// them. Separate from the tab in front (`TabStore.selectedID`): picking tabs doesn't show them.
public struct TabMultiSelection: Equatable, Sendable {
    public private(set) var ids: Set<UUID> = []
    /// Where a ⇧-click range starts: the last tab ⌘-clicked (or the tab in front when nothing was).
    public private(set) var anchor: UUID?

    public init() {}

    public var isEmpty: Bool { ids.isEmpty }
    public var count: Int { ids.count }
    public func contains(_ id: UUID) -> Bool { ids.contains(id) }

    /// ⌘-click: adds or removes a tab. The first ⌘-click also picks the tab in front, like Arc and Finder.
    public mutating func toggle(_ id: UUID, current: UUID?) {
        if ids.isEmpty, let current, current != id { ids.insert(current) }
        if ids.remove(id) == nil { ids.insert(id) }
        anchor = ids.isEmpty ? nil : id
    }

    /// ⇧-click: picks every tab from the anchor to `id` in `order` (the rows you can see), replacing the rest.
    public mutating func extend(to id: UUID, in order: [UUID], current: UUID?) {
        let start = anchor ?? current ?? id
        guard let from = order.firstIndex(of: start), let to = order.firstIndex(of: id) else {
            ids = [id]
            anchor = id
            return
        }
        ids = Set(order[min(from, to)...max(from, to)])
        anchor = start
    }

    public mutating func clear() {
        ids = []
        anchor = nil
    }

    /// Forgets tabs that are gone.
    public mutating func retain(_ existing: Set<UUID>) {
        ids.formIntersection(existing)
        if let anchor, !ids.contains(anchor) { self.anchor = nil }
    }

    /// The picked tabs in list order.
    public func ordered(in order: [UUID]) -> [UUID] { order.filter(ids.contains) }
}
