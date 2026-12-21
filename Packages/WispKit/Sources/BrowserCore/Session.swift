import CoreGraphics
import Foundation

/// What's saved for one tab. `interactionState` is WebKit's archived back/forward list and scroll position.
public struct TabSnapshot: Codable, Sendable, Equatable {
    public var id: UUID
    public var url: URL?
    public var title: String
    public var mark: TabMark?
    public var openedAt: Date?
    /// The tab's own name, if it has one (nil in older sessions).
    public var customTitle: String?
    /// True when `customTitle` came from the assistant (nil in older sessions).
    public var customTitleIsAutomatic: Bool?
    public var isPinned: Bool
    public var interactionState: Data?
    /// When the tab was last used, so auto-archive keeps counting across relaunches. Nil in older sessions.
    public var lastActivated: Date?
    /// The folder it's in (`SpaceTabsSnapshot.folders`). Nil when it's in none, and in older sessions.
    public var folderID: UUID?

    public init(id: UUID, url: URL?, title: String, isPinned: Bool, interactionState: Data?,
                lastActivated: Date? = nil, customTitle: String? = nil, customTitleIsAutomatic: Bool? = nil,
                folderID: UUID? = nil, mark: TabMark? = nil, openedAt: Date? = nil) {
        self.mark = mark
        self.openedAt = openedAt
        self.id = id
        self.url = url
        self.title = title
        self.customTitle = customTitle
        self.customTitleIsAutomatic = customTitleIsAutomatic
        self.isPinned = isPinned
        self.interactionState = interactionState
        self.lastActivated = lastActivated
        self.folderID = folderID
    }
}

/// One Space's tabs in one window.
public struct SpaceTabsSnapshot: Codable, Sendable, Equatable {
    public var spaceID: UUID
    public var tabs: [TabSnapshot]
    public var selectedTabID: UUID?
    public var recentOrder: [UUID]
    /// Tabs shown side by side (nil in older sessions).
    public var splits: [TabSplit]?
    /// Tab folders (nil in older sessions, and when there are none).
    public var folders: [TabFolder]?

    public init(spaceID: UUID, tabs: [TabSnapshot], selectedTabID: UUID?, recentOrder: [UUID],
                splits: [TabSplit]? = nil, folders: [TabFolder]? = nil) {
        self.spaceID = spaceID
        self.tabs = tabs
        self.selectedTabID = selectedTabID
        self.recentOrder = recentOrder
        self.splits = splits
        self.folders = folders
    }
}

public struct WindowSnapshot: Codable, Sendable, Equatable {
    public var id: UUID
    /// Sessions from before Spaces kept one list per window. Newer ones leave it empty and use `spaces`.
    public var tabs: [TabSnapshot]
    public var selectedTabID: UUID?
    public var recentOrder: [UUID]
    public var frame: CGRect?
    public var isSidebarVisible: Bool?
    /// Tabs per Space (nil in sessions from before Spaces).
    public var spaces: [SpaceTabsSnapshot]?
    /// The Space the window was showing.
    public var currentSpaceID: UUID?

    public init(id: UUID, tabs: [TabSnapshot], selectedTabID: UUID?, recentOrder: [UUID], frame: CGRect?,
                isSidebarVisible: Bool?, spaces: [SpaceTabsSnapshot]? = nil, currentSpaceID: UUID? = nil) {
        self.id = id
        self.tabs = tabs
        self.selectedTabID = selectedTabID
        self.recentOrder = recentOrder
        self.frame = frame
        self.isSidebarVisible = isSidebarVisible
        self.spaces = spaces
        self.currentSpaceID = currentSpaceID
    }

    /// Each Space's tabs, fitted to the Spaces that exist now:
    /// - an old session's single list goes to the first Space;
    /// - tabs from a Space that was deleted since move to the first Space, so nothing is lost.
    /// Only Spaces with saved tabs (or folders) are returned.
    public func tabsBySpace(existing spaces: [Space]) -> [SpaceTabsSnapshot] {
        guard let first = spaces.first else { return [] }
        let known = Set(spaces.map(\.id))
        var result: [UUID: SpaceTabsSnapshot] = [:]
        var order: [UUID] = []
        func merge(_ part: SpaceTabsSnapshot) {
            let id = known.contains(part.spaceID) ? part.spaceID : first.id
            if var existing = result[id] {
                existing.tabs += part.tabs
                existing.recentOrder += part.recentOrder
                existing.splits = (existing.splits ?? []) + (part.splits ?? [])
                if let folders = part.folders { existing.folders = (existing.folders ?? []) + folders }
                if existing.selectedTabID == nil { existing.selectedTabID = part.selectedTabID }
                result[id] = existing
            } else {
                result[id] = SpaceTabsSnapshot(spaceID: id, tabs: part.tabs, selectedTabID: part.selectedTabID,
                                               recentOrder: part.recentOrder, splits: part.splits, folders: part.folders)
                order.append(id)
            }
        }
        if !tabs.isEmpty {
            merge(SpaceTabsSnapshot(spaceID: first.id, tabs: tabs, selectedTabID: selectedTabID, recentOrder: recentOrder))
        }
        for part in self.spaces ?? [] where !part.tabs.isEmpty || !(part.folders ?? []).isEmpty { merge(part) }
        return order.compactMap { result[$0] }
    }
}

public struct SessionSnapshot: Codable, Sendable, Equatable {
    public var version = 2
    public var windows: [WindowSnapshot]

    public init(windows: [WindowSnapshot]) {
        self.windows = windows
    }
}

/// Reads and writes the session file atomically. Sent forms never reach it (`SavedPageState`): WebKit's page state has
/// them as plain text, passwords included.
public struct SessionFile: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func load() -> SessionSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SessionSnapshot.self, from: data)
    }

    public func save(_ snapshot: SessionSnapshot) throws {
        var snapshot = snapshot
        snapshot.windows = snapshot.windows.map { window in
            window.mappingTabs { tab in
                var tab = tab
                tab.interactionState = tab.interactionState.flatMap(SavedPageState.withoutSentForms)
                return tab
            }
        }
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: url, options: .atomic)
    }
}
