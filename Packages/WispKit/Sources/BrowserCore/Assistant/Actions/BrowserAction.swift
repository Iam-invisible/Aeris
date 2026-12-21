import Foundation

/// One thing the assistant can do in the browser for you. The model never does these itself: it asks for
/// them through tools, `ActionPlanBuilder` checks each request and turns it into one of these, and the window
/// runs them only once the plan is approved (or, for the low-risk ones, right away in automatic mode).
public enum BrowserAction: Equatable, Sendable {
    // Tabs and Spaces
    case select(UUID)
    case close([UUID])
    case pin([UUID], pinned: Bool)
    case mute([UUID], muted: Bool)
    case move([UUID], toSpace: UUID)
    /// Two tabs side by side: the first on the left.
    case split(UUID, UUID)
    case switchSpace(UUID)
    // Navigation
    case open(URL, newTab: Bool)
    case search(String, newTab: Bool)
    case goBack
    case goForward
    case reload
    case reader
    // On the page (from the page's control list, `PageControl`)
    case scrollTo(PageControl)
    case click(PageControl)
    case fill(PageControl, text: String, submit: Bool)

    /// Whether the action works on the page's contents (needs the page's web view and the page actions mode).
    /// The control a page step acts on.
    public var pageControl: PageControl? {
        switch self {
        case .scrollTo(let control), .click(let control), .fill(let control, _, _): control
        default: nil
        }
    }

    /// Loads another page in a tab, so page steps after it are for that page.
    public var opensPage: Bool {
        switch self {
        case .open, .search, .goBack, .goForward, .reload: true
        default: false
        }
    }

    public var isPageAction: Bool {
        switch self {
        case .scrollTo, .click, .fill: true
        default: false
        }
    }

    /// The tabs the step is about, for the plan card's tab chips.
    public var tabIDs: [UUID] {
        switch self {
        case .select(let id): [id]
        case .close(let ids), .pin(let ids, _), .mute(let ids, _), .move(let ids, _): ids
        case .split(let left, let right): [left, right]
        default: []
        }
    }

    /// How careful Wisp is before doing it.
    public var risk: ActionRisk {
        switch self {
        case .close, .move: .undoable
        case .click(let control): control.clickNeedsConfirmation ? .confirm : .safe
        case .fill(let control, _, let submit): submit && control.submitNeedsConfirmation ? .confirm : .safe
        default: .safe
        }
    }
}

/// How careful to be with an action. In automatic mode safe and undoable steps run right away (undoable ones
/// with Undo); a step that submits, buys, sends or deletes always waits for its own confirm.
public enum ActionRisk: Int, Comparable, Sendable {
    /// Switching, opening, scrolling, pinning: nothing is lost.
    case safe
    /// Closing and moving tabs: Wisp can put them back.
    case undoable
    /// Submitting a form or pressing something like Buy, Send or Delete: can't be taken back.
    case confirm

    public static func < (lhs: ActionRisk, rhs: ActionRisk) -> Bool { lhs.rawValue < rhs.rawValue }
}
