import Foundation

public extension SpacePlace {
    /// What this place puts in the Tools menu, most-used first. Everything else is one click further, in All tools.
    var menuTools: [WispTool] {
        switch self {
        case .study: [.quizMe, .summarize, .lectureNotes, .citePage, .dueDates,
                      .reviewCards, .studySession, .focus, .highlights, .askAssistant]
        case .dev: [.webInspector, .hardReload, .copyMarkdownLink, .screenshot, .splitView, .reader,
                    .activityMonitor, .notes, .focus, .askAssistant]
        case .everyday: [.reader, .translate, .screenshot, .summarize, .boosts, .pageWatch,
                         .compareTabs, .notes, .focus, .askAssistant]
        }
    }
}

/// The tools in the Tools menu, for one place: the ones that act on the page in front, then the ones for any time.
///
/// Pinned tools come first in their group, whatever the place. Why by place after that: the menu has room for about ten tools, and a Study Space and a Dev Space want different ones. When
/// some of a place's own tools are off, everyday and study tools fill the room, so someone with few tools on still sees
/// what they have. Dev tools never do: the Web Inspector is noise outside a Dev Space.
public struct ToolsMenuList: Equatable, Sendable {
    /// Enough tools: past this, other places' tools stop filling in.
    public static let limit = 10
    /// The most in one group, unless more are pinned: the groups sit side by side, so the longer one sets the height.
    public static let groupLimit = 6

    public var page: [WispTool]
    public var anytime: [WispTool]

    /// - Parameter status: as in `ToolSearch.rows`. Tools that are off, or can't be had here, are left out: search
    ///   offers to turn those on, and the menu stays short.
    public init(place: SpacePlace, pinned: [WispTool] = [], limit: Int = Self.limit, status: (WispTool) -> ToolStatus?) {
        var seen = Set<WispTool>()
        var page: [WispTool] = [], anytime: [WispTool] = []
        let others = [SpacePlace.everyday, .study].filter { $0 != place }.flatMap(\.menuTools)
        for tool in pinned + place.menuTools + others {
            guard let status = status(tool), status != .off, seen.insert(tool).inserted else { continue }
            let inGroup = tool.needsPage ? page.count : anytime.count
            // Pins always show, the place's own tools while their group has room, and other places' tools only until
            // the menu has enough.
            let fits = inGroup < Self.groupLimit
                && (place.menuTools.contains(tool) || page.count + anytime.count < limit)
            guard pinned.contains(tool) || fits else { continue }
            if tool.needsPage { page.append(tool) } else { anytime.append(tool) }
        }
        self.page = page
        self.anytime = anytime
    }
}
