import Foundation

/// Portable workspace data. Never export WebKit back lists, device locks, credentials or proxy settings.
public struct SpaceTransfer: Codable, Sendable {
    public var version = 1
    public var space: Space
    public var layout: SpaceTabsSnapshot
    public var cards: [CanvasCard] = []
    public var viewport = CanvasViewport()
    public var images: [UUID: Data] = [:]
    public var live: [LiveTab] = []
    public var planner = StudentPlanner()
    public var tasks: [DailyCheck] = []
    public var workflows: [ResearchWorkflow] = []
    public var deck: [Flashcard] = []
    public static let limit = 100 * 1024 * 1024

    public init(space: Space, parts: [SpaceTabsSnapshot]) {
        self.space = space
        self.space.proxy = nil
        self.space.isLocked = false
        layout = SpaceTabsSnapshot(spaceID: space.id, tabs: parts.flatMap(\.tabs).map {
            var tab = $0
            tab.interactionState = nil
            if let url = tab.url, !CanvasCard.accepts(url) { tab.url = nil; tab.title = "Local page" }
            return tab
        }, selectedTabID: parts.first?.selectedTabID, recentOrder: parts.flatMap(\.recentOrder),
        splits: parts.flatMap { $0.splits ?? [] }, folders: parts.flatMap { $0.folders ?? [] })
    }

    /// Reject ambiguous IDs and unsupported links before creating files or opening pages.
    public var valid: Bool {
        func unique<T: Hashable>(_ values: [T]) -> Bool { Set(values).count == values.count }
        let ids = Set(layout.tabs.map(\.id))
        guard version == 1, space.proxy == nil, !space.isLocked, !space.name.isEmpty,
              ids.count == layout.tabs.count, ids.count <= 5000,
              layout.tabs.allSatisfy({ $0.interactionState == nil && ($0.url.map(CanvasCard.accepts) ?? true) }),
              unique((layout.folders ?? []).map(\.id)),
              unique((layout.splits ?? []).flatMap { [$0.left, $0.right] }),
              (layout.splits ?? []).allSatisfy({ ids.contains($0.left) && ids.contains($0.right) &&
                  (TabSplit.minFraction...TabSplit.maxFraction).contains($0.fraction) }),
              unique(cards.map(\.id)), unique(live.map(\.id)), unique(tasks.map(\.id)), unique(deck.map(\.id)),
              unique(planner.assignments.map(\.id)), unique(workflows.map(\.id)),
              live.allSatisfy({ CanvasCard.accepts($0.reading.url) }),
              planner.assignments.allSatisfy({ assignment in
                  unique(assignment.readings.map(\.id)) && assignment.readings.allSatisfy { CanvasCard.accepts($0.source.url) }
              }),
              deck.allSatisfy({ $0.sourceURL.map(CanvasCard.accepts) ?? true }),
              workflows.allSatisfy({ ResearchWorkflow(name: $0.name, prompt: $0.prompt) != nil }),
              (0.1...2).contains(viewport.zoom) else { return false }
        var imageIDs = Set<UUID>()
        for card in cards {
            switch card.content {
            case .website(let url): if !CanvasCard.accepts(url) { return false }
            case .movie: return false
            case .image: imageIDs.insert(card.id)
            case .note: break
            }
        }
        return imageIDs == Set(images.keys)
    }

    public func freshCopy() -> Self? {
        guard valid else { return nil }
        var copy = self
        copy.space.id = UUID()
        var window = WindowSnapshot(id: UUID(), tabs: [], selectedTabID: nil, recentOrder: [], frame: nil,
                                    isSidebarVisible: nil, spaces: [layout])
        window = window.renamingTabs { _ in UUID() }
        guard var part = window.spaces?.first else { return nil }
        part.spaceID = copy.space.id
        copy.layout = part
        for index in copy.live.indices { copy.live[index].paused = true }
        return copy
    }
}
