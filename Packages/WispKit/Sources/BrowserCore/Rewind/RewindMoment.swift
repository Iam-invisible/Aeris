import Foundation

/// Every regular window as it was at one time: its tabs per Space, and the Spaces themselves (so one deleted since can
/// come back with its name and look).
public struct RewindMoment: Codable, Equatable, Sendable {
    public var date: Date
    public var windows: [WindowSnapshot]
    public var spaces: [Space]

    public init(date: Date, windows: [WindowSnapshot], spaces: [Space]) {
        self.date = date
        self.windows = windows
        self.spaces = spaces
    }

    /// One Space's tabs in one window, as Rewind shows them.
    public struct Group: Identifiable, Sendable {
        public var id: String
        public var space: Space
        /// Which window, counted from 1. Nil when there was only one.
        public var windowNumber: Int?
        public var tabs: [TabSnapshot]
    }

    /// The tabs to show, window by window in the Spaces' order. Empty tabs and Spaces are left out.
    public var groups: [Group] {
        windows.enumerated().flatMap { index, window in
            window.tabsBySpace(existing: spaces).compactMap { part -> Group? in
                guard let space = spaces.first(where: { $0.id == part.spaceID }) else { return nil }
                let shown = part.tabs.filter { $0.url != nil }
                guard !shown.isEmpty else { return nil }
                return Group(id: "\(window.id)-\(space.id)", space: space, windowNumber: windows.count > 1 ? index + 1 : nil,
                             tabs: shown.filter(\.isPinned) + shown.filter { !$0.isPinned })
            }
        }
    }

    /// Every tab with a page.
    public var tabs: [TabSnapshot] {
        windows.flatMap { $0.tabs + ($0.spaces ?? []).flatMap(\.tabs) }.filter { $0.url != nil }
    }

    /// Spaces that had tabs then and don't exist any more.
    public func missingSpaces(existing: [Space]) -> [Space] {
        let known = Set(existing.map(\.id))
        let used = Set(windows.flatMap { $0.spaces ?? [] }.filter { !$0.tabs.isEmpty }.map(\.spaceID))
        return spaces.filter { used.contains($0.id) && !known.contains($0.id) }
    }
}

/// A moment on the timeline, without its tabs.
public struct RewindMark: Identifiable, Equatable, Sendable {
    public var id: Int64
    public var date: Date
    public var tabCount: Int

    public init(id: Int64, date: Date, tabCount: Int) {
        self.id = id
        self.date = date
        self.tabCount = tabCount
    }
}

/// How long Rewind keeps moments.
public enum RewindKeep: String, Codable, CaseIterable, Sendable, Identifiable {
    case day, week, month

    public var id: String { rawValue }
    public var interval: TimeInterval {
        switch self {
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        }
    }
    public var displayName: String {
        switch self {
        case .day: "1 day"
        case .week: "1 week"
        case .month: "1 month"
        }
    }
}

/// Which old moments go, so a month stays small and easy to slide through: everything from the last day, one per
/// quarter hour for a week, one per hour after that.
public enum RewindPolicy {
    public static func toDrop(_ marks: [RewindMark], now: Date, keep: RewindKeep) -> [Int64] {
        var drop: [Int64] = []
        var best: [String: RewindMark] = [:]
        let newest = marks.max { $0.date < $1.date }?.id
        for mark in marks where mark.id != newest {
            let age = now.timeIntervalSince(mark.date)
            if age > keep.interval { drop.append(mark.id); continue }
            guard age > 86_400 else { continue }
            let span: TimeInterval = age > 7 * 86_400 ? 3600 : 900
            let bucket = "\(Int(span))-\(Int((mark.date.timeIntervalSinceReferenceDate / span).rounded(.down)))"
            // The fullest one wins: what people look for is what they had before they closed it.
            if let other = best[bucket] {
                let wins = (mark.tabCount, mark.date) > (other.tabCount, other.date)
                drop.append(wins ? other.id : mark.id)
                if wins { best[bucket] = mark }
            } else {
                best[bucket] = mark
            }
        }
        return drop
    }
}

public extension WindowSnapshot {
    /// The snapshot with other tab ids: `id` gives each tab its new one. Used when a moment comes back, because the old
    /// ids may belong to tabs that are open now.
    func renamingTabs(_ id: (TabSnapshot) -> UUID) -> WindowSnapshot {
        func renamed(_ tabs: [TabSnapshot], _ selected: UUID?, _ order: [UUID], _ splits: [TabSplit]?)
            -> (tabs: [TabSnapshot], selected: UUID?, order: [UUID], splits: [TabSplit]?) {
            let names = Dictionary(tabs.map { ($0.id, id($0)) }, uniquingKeysWith: { first, _ in first })
            return (tabs.map { tab in
                var tab = tab
                tab.id = names[tab.id] ?? tab.id
                // A fresh start: with the old date, auto-archive would put it away again at once.
                tab.lastActivated = nil
                return tab
            }, selected.flatMap { names[$0] }, order.compactMap { names[$0] }, splits?.compactMap { split in
                guard let left = names[split.left], let right = names[split.right] else { return nil }
                return TabSplit(left: left, right: right, fraction: split.fraction)
            })
        }
        var copy = self
        (copy.tabs, copy.selectedTabID, copy.recentOrder, _) = renamed(tabs, selectedTabID, recentOrder, nil)
        copy.spaces = spaces?.map { part in
            var part = part
            (part.tabs, part.selectedTabID, part.recentOrder, part.splits) = renamed(part.tabs, part.selectedTabID, part.recentOrder, part.splits)
            return part
        }
        return copy
    }
}

/// Which window each of a moment's windows comes back in.
public struct RewindWindowPlan: Equatable, Sendable {
    /// For each of the moment's windows, the open window to reuse. Nil opens a new one.
    public var targets: [UUID?]
    /// Open windows that weren't there then.
    public var closing: [UUID]

    /// - Parameter open: the regular windows open now, front one first.
    public init(then: [UUID], open: [UUID]) {
        var free = open
        var targets: [UUID?] = then.map { id in
            guard let index = free.firstIndex(of: id) else { return nil }
            return free.remove(at: index)
        }
        for index in targets.indices where targets[index] == nil && !free.isEmpty { targets[index] = free.removeFirst() }
        self.targets = targets
        closing = free
    }
}
