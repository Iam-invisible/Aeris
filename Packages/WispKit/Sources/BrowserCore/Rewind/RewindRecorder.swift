import Foundation

/// Decides which session saves become moments on Rewind's timeline.
///
/// Why not every save: one happens a second after any tab change, and a timeline of those would be noise. So a change
/// makes a moment at most once a minute, with one exception that matters most: when tabs close that no moment has yet,
/// the state from just before is kept, so "I closed everything" always has something to go back to. There are no
/// timers; a change that had to wait is kept when the next one comes, when Rewind opens, or when Wisp quits.
public struct RewindRecorder: Sendable {
    static let minimumGap: TimeInterval = 60
    /// The gap when tabs would be lost.
    static let rescueGap: TimeInterval = 15
    /// Scrolling or switching tabs alone makes a moment only this often.
    static let quietGap: TimeInterval = 600

    private struct Layout: Equatable, Sendable {
        struct Tab: Hashable, Sendable {
            var id: UUID, window: UUID, space: UUID?, url: URL?, isPinned: Bool, folder: UUID?
        }
        var tabs: [Tab]
        var ids: Set<UUID>

        init(_ moment: RewindMoment) {
            tabs = moment.windows.flatMap { window in
                (window.spaces ?? []).flatMap { part in
                    part.tabs.filter { $0.url != nil }.map {
                        Tab(id: $0.id, window: window.id, space: part.spaceID, url: $0.url, isPinned: $0.isPinned, folder: $0.folderID)
                    }
                }
            }
            ids = Set(tabs.map(\.id))
        }
    }

    private var last: (date: Date, layout: Layout)?
    /// The newest state not on the timeline yet, and since when its tabs have been like that.
    private var waiting: (moment: RewindMoment, layout: Layout, since: Date)?

    public init() {}

    /// The moments to keep now that the session is like this, oldest first.
    public mutating func sessionChanged(to moment: RewindMoment) -> [RewindMoment] {
        let layout = Layout(moment)
        let now = moment.date
        var kept: [RewindMoment] = []
        if let waiting, let last, waiting.layout != last.layout, waiting.layout != layout {
            let closed = waiting.layout.ids.subtracting(layout.ids)
            let wouldLose = !closed.isSubset(of: last.layout.ids) && now.timeIntervalSince(last.date) >= Self.rescueGap
            if wouldLose || now.timeIntervalSince(waiting.since) >= Self.minimumGap {
                kept.append(waiting.moment)
                self.last = (waiting.moment.date, waiting.layout)
            }
        }
        let since = waiting?.layout == layout ? waiting!.since : now
        waiting = (moment, layout, since)
        // Nothing open is nothing to go back to.
        guard !layout.tabs.isEmpty else { return kept }
        let gap = last.map { now.timeIntervalSince($0.date) } ?? .infinity
        if gap >= (layout == last?.layout ? Self.quietGap : Self.minimumGap) {
            kept.append(moment)
            last = (now, layout)
            waiting = nil
        }
        return kept
    }

    /// What's still waiting, if its tabs aren't on the timeline yet (Wisp is quitting).
    public mutating func flush() -> RewindMoment? {
        defer { waiting = nil }
        guard let waiting, waiting.layout != last?.layout, !waiting.layout.tabs.isEmpty else { return nil }
        last = (waiting.moment.date, waiting.layout)
        return waiting.moment
    }

    /// Whether the timeline's newest moment already has these tabs.
    public func endsWith(_ moment: RewindMoment) -> Bool { last?.layout == Layout(moment) }

    /// A moment that was kept regardless (Rewind opened, or is about to go back).
    public mutating func kept(_ moment: RewindMoment) {
        last = (moment.date, Layout(moment))
        waiting = nil
    }

    /// History was cleared: what's waiting holds it too.
    public mutating func forget() {
        last = nil
        waiting = nil
    }
}
