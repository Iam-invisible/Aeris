import Foundation

/// What the window knows when deciding whether a first-use hint fits right now.
///
/// Why: hints depend on a handful of plain facts (how long you've used Wisp, what's on screen), which the Shell
/// gathers cheaply when it's about to show one. Keeping them in a value keeps `FirstUseHint.next` pure.
public struct HintContext: Sendable, Equatable {
    public var launches: Int
    public var daysSinceFirstLaunch: Int
    public var openTabs: Int
    public var spaceCount: Int
    public var isOnStartPage: Bool
    /// A web page is in front (not the start page or an app page).
    public var isOnWebPage: Bool
    /// Reader found an article on the page in front.
    public var isOnArticle: Bool
    public var enabledFeatures: Set<BrowserFeature>
    /// The current Space's place: study tips stay out of Dev Spaces.
    public var place: SpacePlace

    public init(launches: Int, daysSinceFirstLaunch: Int = 0, openTabs: Int = 0, spaceCount: Int = 1,
                isOnStartPage: Bool = false, isOnWebPage: Bool = false, isOnArticle: Bool = false,
                enabledFeatures: Set<BrowserFeature> = Set(BrowserFeature.allCases), place: SpacePlace = .everyday) {
        self.place = place
        self.launches = launches
        self.daysSinceFirstLaunch = daysSinceFirstLaunch
        self.openTabs = openTabs
        self.spaceCount = spaceCount
        self.isOnStartPage = isOnStartPage
        self.isOnWebPage = isOnWebPage
        self.isOnArticle = isOnArticle
        self.enabledFeatures = enabledFeatures
    }
}

/// A one-line tip shown once, at a moment it's useful, that goes away for good when dismissed or when its tool
/// is used.
///
/// Why: Wisp's best tools are one gesture away but invisible (right-click to explain, "/" in the search bar,
/// drag a tab to split). A light hint at the right moment teaches the gesture once. Only one shows at a time,
/// and at most one new hint a day, so Wisp never nags.
public enum FirstUseHint: String, CaseIterable, Codable, Sendable, Identifiable {
    case commandBarTools, studySession, explainSimply, splitView, spaces, peek

    /// The ID it's dismissed and shown under in `DiscoveryState`.
    public var id: String { "hint." + rawValue }

    public var message: String {
        switch self {
        case .commandBarTools: "Type / in the search bar to find any tool."
        case .studySession: "Studying? Start a session and \(Brand.name) blocks distractions until the break."
        case .explainSimply: "Right-click any sentence to have it explained simply."
        case .splitView: "Drag a tab to the edge of the page to see two at once."
        case .spaces: "Make a Space for each class to keep its tabs together."
        case .peek: "Shift-click a link to peek at it without leaving the page."
        }
    }

    /// When it shows, for docs and debugging.
    public var trigger: String {
        switch self {
        case .commandBarTools: "On the start page, from the first launch."
        case .studySession: "On the start page, from the second launch."
        case .explainSimply: "On an article, from the second launch."
        case .splitView: "With four or more tabs open, from the second launch."
        case .spaces: "With eight or more tabs in one Space, from the third launch."
        case .peek: "On a web page, from the third launch."
        }
    }

    /// The tool that, once used, makes the hint unnecessary. Hints with none (Explain simply, "/", Peek) are
    /// dismissed by the Shell when the gesture is used.
    public var relatedTool: WispTool? {
        switch self {
        case .studySession: .studySession
        case .splitView: .splitView
        case .spaces: .newSpace
        case .commandBarTools, .explainSimply, .peek: nil
        }
    }

    /// Features that must be on for the hint to mean anything.
    public var requiredFeatures: [BrowserFeature] {
        switch self {
        case .studySession: [.studySessions]
        case .explainSimply: [.explainSimply, .assistant]
        case .commandBarTools, .splitView, .spaces, .peek: []
        }
    }

    /// Whether the moment fits, ignoring history.
    func fits(_ context: HintContext) -> Bool {
        guard requiredFeatures.allSatisfy(context.enabledFeatures.contains) else { return false }
        switch self {
        case .commandBarTools: return context.isOnStartPage
        case .studySession: return context.isOnStartPage && context.launches >= 2 && context.place != .dev
        case .explainSimply: return context.isOnArticle && context.launches >= 2 && context.place != .dev
        case .splitView: return context.isOnWebPage && context.openTabs >= 4 && context.launches >= 2
        case .spaces: return context.openTabs >= 8 && context.spaceCount <= 1 && context.launches >= 3
        case .peek: return context.isOnWebPage && context.launches >= 3
        }
    }

    /// Whether history rules it out for good.
    public func isRetired(in state: DiscoveryState) -> Bool {
        state.dismissed.contains(id) || relatedTool.map(state.used.contains) == true
    }

    /// The hint to show now, if any. A hint first shown today keeps showing (where it fits) until dismissed; once
    /// a hint has been shown today, no other new one starts until tomorrow.
    public static func next(state: DiscoveryState, context: HintContext, now: Date,
                            calendar: Calendar = .current) -> FirstUseHint? {
        let today = DayKey.key(for: now, calendar: calendar)
        let shownToday = allCases.filter { hint in
            state.lastShown[hint.id].map { DayKey.key(for: $0, calendar: calendar) == today } == true
        }
        if !shownToday.isEmpty {
            return shownToday.first { !$0.isRetired(in: state) && $0.fits(context) }
        }
        return allCases.first { !$0.isRetired(in: state) && $0.fits(context) }
    }
}
