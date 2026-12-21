import BrowserCore
import Foundation
import Observation

/// What the everyday helpers keep for one window: which tabs floated their video, the chips offered over pages
/// ("Put back what you typed?", "Continue from 40%", due dates), and timers for pages being read. Made the first
/// time a helper needs it, kept in memory only.
@MainActor
@Observable
final class ConveniencesWindowState {
    // MARK: Picture in picture and one sound at a time

    /// The tab that was in front, to know which one was left when the selection changes.
    @ObservationIgnored var lastSelectedID: UUID?
    @ObservationIgnored var isObservingSelection = false
    /// Tabs whose video Wisp floated when you switched away (brought back when you return).
    @ObservationIgnored var floatedTabs: Set<UUID> = []
    /// A tab that just started playing, waiting a moment before pausing the others (short blips don't count).
    @ObservationIgnored var startTasks: [UUID: Task<Void, Never>] = [:]

    // MARK: Chips over the page

    /// "Put back what you typed?" for a tab's page.
    var typedTextOffers: [UUID: TypedTextOffer] = [:]
    /// "Continue from 40%" for a tab's page.
    var readingOffers: [UUID: ReadingOffer] = [:]
    /// Due dates found on a tab's page.
    var dueDateOffers: [UUID: DueDateOffer] = [:]
    /// Pages whose due-date card was closed: not offered again by themselves while this window is open.
    @ObservationIgnored var dismissedDueDatePages: Set<String> = []

    // MARK: Reading

    /// Waits 20 seconds on a page before its text is added to "Where did I read that?".
    @ObservationIgnored var dwellTasks: [UUID: Task<Void, Never>] = [:]
    /// Pages already indexed this visit (by tab), so a page isn't read twice.
    @ObservationIgnored var indexedPages: [UUID: URL] = [:]

    // MARK: Cite this page

    var citation: CitationCardState?

    // MARK: Highlights

    /// Bumped to open Notes on its Highlights tab (the tool finder's "Highlights").
    var highlightsRequest = 0

    // MARK: Ideas you know

    /// What was found on each tab's page.
    var ideaPages: [UUID: IdeaPage] = [:]
    /// The underlined idea the pointer rests on.
    var ideaCard: IdeaCardState?
    /// Pages whose count was offered: not again by itself while this window is open.
    @ObservationIgnored var offeredIdeaPages: Set<String> = []
    @ObservationIgnored var ideaTasks: [UUID: Task<Void, Never>] = [:]

    // MARK: Rewind

    /// You just went back in time: the way to return.
    var rewindReturn: RewindReturn?

    // MARK: Text in images

    /// The text of the picture whose words are selectable now (for "Copy all text").
    var liveText: String?
    /// Whether that text can be selected on the picture, or only copied (Live Text's detailed model failed).
    var liveTextSelectable = true

    func forget(_ tabID: UUID) {
        typedTextOffers[tabID] = nil
        readingOffers[tabID] = nil
        dueDateOffers[tabID] = nil
        forgetIdeas(tabID)
        dwellTasks.removeValue(forKey: tabID)?.cancel()
        indexedPages[tabID] = nil
        startTasks.removeValue(forKey: tabID)?.cancel()
        floatedTabs.remove(tabID)
    }
}

/// Text typed on this page before it closed, crashed or reloaded.
struct TypedTextOffer: Equatable {
    let url: URL
    let drafts: [TypedTextDraft]
}

/// How far you read this page last time.
struct ReadingOffer: Equatable {
    let url: URL
    let position: ReadingPosition
}

/// Assignment due dates found on the page.
struct DueDateOffer: Equatable {
    let url: URL
    let items: [DueDateItem]
}

/// The "Cite this page" card.
struct CitationCardState: Equatable {
    let source: CitationSource
    var style: CitationStyle
}
