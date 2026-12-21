import Foundation

/// What the assistant can see when it plans actions: the current Space's tabs, the Spaces, and (when page
/// actions are on) the selected page's controls. Plain values, taken from the window just before planning.
public struct ActionContext: Equatable, Sendable {
    public struct Tab: Equatable, Sendable {
        public var id: UUID
        public var title: String
        public var url: URL?
        public var isPinned: Bool
        public var isMuted: Bool
        public var isSelected: Bool
        /// Picked with ⌘-click or ⇧-click: "these tabs".
        public var isPicked: Bool
        public var lastActivated: Date

        public init(id: UUID, title: String, url: URL?, isPinned: Bool = false, isMuted: Bool = false,
                    isSelected: Bool = false, isPicked: Bool = false, lastActivated: Date = .distantPast) {
            self.id = id
            self.title = title
            self.url = url
            self.isPinned = isPinned
            self.isMuted = isMuted
            self.isSelected = isSelected
            self.isPicked = isPicked
            self.lastActivated = lastActivated
        }

        /// "github.com" from "https://www.github.com/…".
        public var host: String {
            let host = url?.host()?.lowercased() ?? ""
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
    }

    public struct SpaceInfo: Equatable, Sendable {
        public var id: UUID
        public var name: String

        public init(id: UUID, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// The current Space's tabs, in sidebar order (pinned first). The model refers to them by number.
    public var tabs: [Tab]
    public var spaces: [SpaceInfo]
    public var currentSpaceID: UUID?
    /// Tab actions are allowed (their mode isn't off).
    public var allowsTabActions: Bool
    /// The selected page's controls, or nil when page actions are off or there's no page.
    public var pageControls: [PageControl]?
    /// Page actions are allowed (their mode isn't off), even with no page open yet: a plan can open one first.
    public var allowsPageActions: Bool

    /// The prompt lists at most this many tabs, so it fits the on-device model's small context.
    public static let maxTabs = 50

    public init(tabs: [Tab], spaces: [SpaceInfo], currentSpaceID: UUID?, allowsTabActions: Bool = true,
                pageControls: [PageControl]? = nil, allowsPageActions: Bool? = nil) {
        self.allowsPageActions = allowsPageActions ?? (pageControls != nil)
        self.tabs = Array(tabs.prefix(Self.maxTabs))
        self.spaces = spaces
        self.currentSpaceID = currentSpaceID
        self.allowsTabActions = allowsTabActions
        self.pageControls = pageControls
    }

    public var selectedTab: Tab? { tabs.first(where: \.isSelected) }
    public var currentSpace: SpaceInfo? { spaces.first { $0.id == currentSpaceID } }

    public func tab(_ id: UUID) -> Tab? { tabs.first { $0.id == id } }

    /// A Space by name, forgiving case, a trailing "Space" and partial names ("work" finds "Work stuff").
    public func space(named raw: String) -> SpaceInfo? {
        var wanted = PageControlMatcher.normalized(raw)
        for word in ["the ", "my "] where wanted.hasPrefix(word) { wanted.removeFirst(word.count) }
        if wanted.hasSuffix(" space") { wanted.removeLast(" space".count) }
        guard !wanted.isEmpty else { return nil }
        let names = spaces.map { ($0, PageControlMatcher.normalized($0.name)) }
        return names.first { $0.1 == wanted }?.0
            ?? names.first { $0.1.hasPrefix(wanted) }?.0
            ?? names.first { " \($0.1) ".contains(" \(wanted) ") }?.0
    }
}
