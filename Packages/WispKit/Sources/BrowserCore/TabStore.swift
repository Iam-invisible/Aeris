import Foundation
import Observation

/// Where a new tab goes in the list.
public enum TabPlacement: Sendable, Equatable {
    /// Top of the regular (unpinned) tabs. Used by sidebar layouts, like Arc.
    case start
    /// End of the list. Used by compact layouts, like Safari/Chrome.
    case end
    /// Right after another tab, e.g. a link opened from it.
    case after(UUID)
}

/// The tabs of one window: order, selection, recently-used order and recently closed tabs.
/// Pure logic, no WebKit, so it's unit-tested and reusable on iOS.
@MainActor
@Observable
public final class TabStore {
    /// The flat tab order. A folder's tabs are always next to each other (see `normalizeFolders()`).
    public internal(set) var tabs: [BrowserTab] = []
    public private(set) var selectedID: UUID?
    /// Most recently selected first. Drives Control-Tab and "what to show after closing a tab".
    public private(set) var recentOrder: [UUID] = []
    /// Pairs of tabs shown side by side. A tab is in at most one.
    public internal(set) var splits: [TabSplit] = []
    /// Named groups of tabs, pinned or regular. Order matters only for folders with no tabs.
    public internal(set) var folders: [TabFolder] = []
    /// Tabs picked with ⌘-click or ⇧-click, for actions on several tabs at once.
    public internal(set) var multiSelection = TabMultiSelection()

    /// What we need to bring a closed tab back.
    public struct ClosedTab: Sendable {
        public var url: URL?
        public var title: String
        public var mark: TabMark?
        public var openedAt: Date
        /// A name the user typed (automatic names aren't kept; the page gets a fresh one).
        public var customTitle: String?
        public var isPinned: Bool
        public var index: Int
        public var interactionState: Data?
        /// The folder it was in, put back on reopen if that folder still exists.
        public var folderID: UUID?
    }

    @ObservationIgnored private var closed: [ClosedTab] = []
    @ObservationIgnored private let closedLimit = 50

    public init() {}

    // MARK: Queries

    public var selectedTab: BrowserTab? { selectedID.flatMap(tab) }
    public var pinnedTabs: [BrowserTab] { tabs.filter(\.isPinned) }
    public var regularTabs: [BrowserTab] { tabs.filter { !$0.isPinned } }
    /// Visual order: pinned tabs first, then regular tabs.
    public var orderedTabs: [BrowserTab] { pinnedTabs + regularTabs }
    public var hasClosedTabs: Bool { !closed.isEmpty }

    public func tab(_ id: UUID) -> BrowserTab? { tabs.first { $0.id == id } }

    public func split(containing id: UUID) -> TabSplit? { splits.first { $0.contains(id) } }

    /// The split to show right now (the selected tab's), if any.
    public var selectedSplit: TabSplit? { selectedID.flatMap(split(containing:)) }

    // MARK: Split view

    /// Shows `id` beside `other`, on the left or right. Either tab leaves any split it was in, `id` moves
    /// next to `other` in the list, and `id` becomes the focused pane.
    public func makeSplit(_ id: UUID, with other: UUID, onLeft: Bool) {
        guard id != other, let moving = tab(id), let anchor = tab(other) else { return }
        splits.removeAll { $0.contains(id) || $0.contains(other) }
        moving.isPinned = anchor.isPinned
        moving.folderID = anchor.folderID
        var reordered = orderedTabs.filter { $0.id != id }
        let index = reordered.firstIndex { $0.id == other }!
        reordered.insert(moving, at: onLeft ? index : index + 1)
        tabs = reordered
        splits.append(onLeft ? TabSplit(left: id, right: other) : TabSplit(left: other, right: id))
        normalizeFolders()
        select(id)
    }

    /// Back to showing one tab at a time.
    public func removeSplit(containing id: UUID) {
        splits.removeAll { $0.contains(id) }
    }

    public func setSplitFraction(_ fraction: Double, containing id: UUID) {
        guard let index = splits.firstIndex(where: { $0.contains(id) }) else { return }
        splits[index] = TabSplit(left: splits[index].left, right: splits[index].right, fraction: fraction)
    }

    /// Swaps the two panes.
    public func swapSplit(containing id: UUID) {
        guard let index = splits.firstIndex(where: { $0.contains(id) }) else { return }
        let split = splits[index]
        splits[index] = TabSplit(left: split.right, right: split.left, fraction: 1 - split.fraction)
    }

    // MARK: Mutations

    public func add(_ tab: BrowserTab, placement: TabPlacement = .end, select: Bool = true) {
        switch placement {
        case .end:
            tabs.append(tab)
        case .start:
            let index = tabs.firstIndex { !$0.isPinned } ?? tabs.count
            tabs.insert(tab, at: index)
        case .after(let anchor):
            if let index = tabs.firstIndex(where: { $0.id == anchor }) {
                tabs.insert(tab, at: index + 1)
            } else {
                tabs.append(tab)
            }
        }
        normalizeFolders()
        if select {
            self.select(tab.id)
        } else {
            recentOrder.append(tab.id)
        }
    }

    public func insert(_ tab: BrowserTab, at index: Int, select: Bool = true) {
        tabs.insert(tab, at: min(max(index, 0), tabs.count))
        normalizeFolders()
        if select { self.select(tab.id) } else { recentOrder.append(tab.id) }
    }

    public func select(_ id: UUID) {
        guard let tab = tab(id) else { return }
        // The outgoing tab was in front until now, so its idle time (for tab sleep) starts here.
        if let previous = selectedID.flatMap(self.tab), previous.id != id { previous.lastActivated = .now }
        selectedID = id
        recentOrder.removeAll { $0 == id }
        recentOrder.insert(id, at: 0)
        tab.lastActivated = .now
    }

    /// Removes the tab, remembers it for "Reopen Closed Tab" (unless `remember` is false, e.g. when it moves
    /// to another Space), and selects the most recently used remaining tab.
    @discardableResult
    public func close(_ id: UUID, remember: Bool = true) -> BrowserTab? {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        let tab = tabs.remove(at: index)
        recentOrder.removeAll { $0 == id }
        splits.removeAll { $0.contains(id) }
        if multiSelection.contains(id) { multiSelection.retain(Set(tabs.map(\.id))) }
        if remember, tab.url != nil {
            closed.append(ClosedTab(url: tab.url, title: tab.title,
                                    mark: tab.mark, openedAt: tab.openedAt,
                                    customTitle: tab.customTitleIsAutomatic ? nil : tab.customTitle,
                                    isPinned: tab.isPinned, index: index,
                                    interactionState: tab.pendingInteractionState, folderID: tab.folderID))
            if closed.count > closedLimit { closed.removeFirst(closed.count - closedLimit) }
        }
        if selectedID == id {
            selectedID = nil
            if let next = recentOrder.first { select(next) }
        }
        return tab
    }

    public func popClosed() -> ClosedTab? { closed.popLast() }

    /// Drops closed tabs whose page matches, so Reopen Closed Tab can't bring back a site that was forgotten.
    public func forgetClosed(where matches: (URL) -> Bool) {
        closed.removeAll { $0.url.map(matches) ?? false }
    }

    /// Pins or unpins a tab. A tab in a folder leaves it (the folder stays where it is).
    public func setPinned(_ id: UUID, _ pinned: Bool) {
        guard let tab = tab(id), tab.isPinned != pinned else { return }
        tab.folderID = nil
        tab.isPinned = pinned
        normalizeFolders()
    }

    /// Drag-and-drop reordering: puts `id` where `target` is (before it when moving up, after it when moving
    /// down) and adopts the target's pinned state and folder, so dragging into the pinned section pins the tab.
    public func move(_ id: UUID, to target: UUID) {
        move([id], to: target)
    }

    /// Moves several tabs together (a multi-selection being dragged), keeping their order. They land after
    /// `target` when the first of them was above it, before it otherwise, and adopt its pinned state and folder.
    public func move(_ ids: [UUID], to target: UUID) {
        let moving = Set(ids)
        guard !moving.contains(target), let targetTab = tab(target) else { return }
        let visual = orderedTabs
        let group = visual.filter { moving.contains($0.id) }
        guard let first = group.first, let from = visual.firstIndex(where: { $0 === first }),
              let to = visual.firstIndex(where: { $0.id == target }) else { return }
        for tab in group {
            tab.isPinned = targetTab.isPinned
            tab.folderID = targetTab.folderID
        }
        var reordered = visual.filter { !moving.contains($0.id) }
        let targetIndex = reordered.firstIndex { $0.id == target }!
        reordered.insert(contentsOf: group, at: from < to ? targetIndex + 1 : targetIndex)
        tabs = reordered
        normalizeFolders()
    }

    /// Puts the regular (unpinned) tabs in the given order, as Tidy Tabs suggests. Tabs not listed keep their
    /// order after the listed ones; pinned tabs don't move.
    public func arrange(regular order: [UUID]) {
        let regular = regularTabs
        let position = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        let listed = regular.filter { position[$0.id] != nil }.sorted { position[$0.id]! < position[$1.id]! }
        let rest = regular.filter { position[$0.id] == nil }
        tabs = pinnedTabs + listed + rest
        normalizeFolders()
    }

    /// Moves a tab to the end of the pinned section (pinning it) or the start of the regular section.
    public func moveToSection(_ id: UUID, pinned: Bool) {
        moveToSection([id], pinned: pinned)
    }

    /// Moves several tabs to the end of the pinned section or the start of the regular one, out of any folder.
    public func moveToSection(_ ids: [UUID], pinned: Bool) {
        let moving = Set(ids)
        let group = orderedTabs.filter { moving.contains($0.id) }
        guard !group.isEmpty else { return }
        var reordered = orderedTabs.filter { !moving.contains($0.id) }
        for tab in group {
            tab.isPinned = pinned
            tab.folderID = nil
        }
        let index = reordered.firstIndex { !$0.isPinned } ?? reordered.count
        reordered.insert(contentsOf: group, at: index)
        tabs = reordered
        normalizeFolders()
    }

    /// ⌘1…⌘8 select by visual position; ⌘9 always selects the last tab.
    public func selectNumber(_ number: Int) {
        let ordered = orderedTabs
        guard !ordered.isEmpty else { return }
        let index = number >= 9 ? ordered.count - 1 : number - 1
        guard ordered.indices.contains(index) else { return }
        select(ordered[index].id)
    }

    /// Next/previous tab in visual order, wrapping around.
    public func selectAdjacent(_ offset: Int) {
        let ordered = orderedTabs
        guard !ordered.isEmpty else { return }
        let current = ordered.firstIndex { $0.id == selectedID } ?? 0
        let next = ((current + offset) % ordered.count + ordered.count) % ordered.count
        select(ordered[next].id)
    }

    /// Replaces everything with restored tabs (session restore). Doesn't touch WebKit.
    public func restore(tabs: [BrowserTab], selectedID: UUID?, recentOrder: [UUID], splits: [TabSplit] = [],
                        folders: [TabFolder] = []) {
        self.tabs = tabs
        var seenFolders = Set<UUID>()
        self.folders = folders.filter { seenFolders.insert($0.id).inserted }
        multiSelection.clear()
        normalizeFolders()
        let ids = Set(tabs.map(\.id))
        var used = Set<UUID>()
        self.splits = splits.filter { split in
            guard split.left != split.right, ids.contains(split.left), ids.contains(split.right),
                  !used.contains(split.left), !used.contains(split.right) else { return false }
            used.formUnion([split.left, split.right])
            return true
        }
        var order = recentOrder.filter(ids.contains)
        for tab in tabs where !order.contains(tab.id) { order.append(tab.id) }
        self.recentOrder = order
        self.selectedID = selectedID.flatMap { ids.contains($0) ? $0 : nil } ?? order.first
    }
}
