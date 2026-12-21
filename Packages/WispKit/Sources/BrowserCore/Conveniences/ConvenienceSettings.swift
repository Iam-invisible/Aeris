import Foundation

/// Switches for Wisp's small everyday helpers: link peek by long-press, picture in picture when you switch away
/// from a video, one video at a time, keeping what you type, reading positions, highlights, "where did I read
/// that?", citations, due dates, text in images and inline answers. Each one is on by default and costs nothing
/// until it's used; turning one off removes its page script on the next load.
///
/// Why one struct: they're small, independent options that belong to different Settings panes. Keeping them
/// together means one `BrowserSettings` key, and decoding fills in defaults for any helper added later.
public struct ConvenienceSettings: Codable, Equatable, Sendable {
    /// Holding the mouse on a link for a moment opens it in Peek (⇧-click always does).
    public var peekOnLongPress = true
    /// Switching away from a tab whose video is playing floats the video in picture in picture.
    public var autoPictureInPicture = true
    /// Starting sound in one tab pauses what's playing in the others.
    public var oneMediaAtATime = true
    /// Where floated videos play (Picture in Picture and switching away from a playing video).
    public var floatingVideo: FloatingVideoStyle = .wisp
    /// Text typed into a page is kept on this Mac (encrypted, for 24 hours) so it can be put back.
    public var keepTypedText = true
    /// Long pages remember how far you read.
    public var readingPositions = true
    /// Select text and press H to highlight it; highlights come back when you return.
    public var highlights = true
    /// Pages you stayed on are searchable by their words, from the command bar and History.
    public var pageTextSearch = true
    /// "Cite this page" in the page menu and the tool finder.
    public var citations = true
    /// Assignment due dates on Canvas, Google Classroom and syllabus pages, with a sidebar countdown.
    public var dueDates = true
    /// Where due dates go: Reminders or Calendar.
    public var dueDateTarget: DueDateTarget = .reminders
    /// Ideas from your flashcards, explanations and highlights are underlined on pages, and new ones counted.
    public var knownIdeas = true
    /// Keep how your tabs and Spaces were, to go back to (Rewind).
    public var rewind = true
    /// How long Rewind keeps them.
    public var rewindKeep: RewindKeep = .month
    /// Select and copy text in images and paused videos.
    public var liveText = true
    /// Time zones, units and currencies answered right in the command bar.
    public var inlineAnswers = true
    /// The citation style picked last.
    public var citationStyle: CitationStyle = .apa

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let d = ConvenienceSettings()
        peekOnLongPress = value(.peekOnLongPress, d.peekOnLongPress)
        autoPictureInPicture = value(.autoPictureInPicture, d.autoPictureInPicture)
        oneMediaAtATime = value(.oneMediaAtATime, d.oneMediaAtATime)
        floatingVideo = value(.floatingVideo, d.floatingVideo)
        keepTypedText = value(.keepTypedText, d.keepTypedText)
        readingPositions = value(.readingPositions, d.readingPositions)
        highlights = value(.highlights, d.highlights)
        pageTextSearch = value(.pageTextSearch, d.pageTextSearch)
        citations = value(.citations, d.citations)
        dueDates = value(.dueDates, d.dueDates)
        dueDateTarget = value(.dueDateTarget, d.dueDateTarget)
        knownIdeas = value(.knownIdeas, d.knownIdeas)
        rewind = value(.rewind, d.rewind)
        rewindKeep = value(.rewindKeep, d.rewindKeep)
        liveText = value(.liveText, d.liveText)
        inlineAnswers = value(.inlineAnswers, d.inlineAnswers)
        citationStyle = value(.citationStyle, d.citationStyle)
    }
}

/// Where a caught due date is added.
public enum DueDateTarget: String, Codable, CaseIterable, Sendable, Identifiable {
    case reminders, calendar

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .reminders: "Reminders"
        case .calendar: "Calendar"
        }
    }
}
