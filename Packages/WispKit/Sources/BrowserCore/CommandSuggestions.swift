import Foundation

/// An open tab as the command bar sees it (it may be in another window).
public struct OpenTabInfo: Equatable, Sendable {
    public var windowID: UUID
    public var tabID: UUID
    public var title: String
    public var url: URL?
    /// The tab's Space, shown beside the match when there's more than one Space.
    public var spaceName: String?
    /// Which website data the tab uses, so the command bar only offers tabs signed in the same way.
    public var profileID: String?

    public init(windowID: UUID, tabID: UUID, title: String, url: URL?, spaceName: String? = nil,
                profileID: String? = nil) {
        self.windowID = windowID
        self.tabID = tabID
        self.title = title
        self.url = url
        self.spaceName = spaceName
        self.profileID = profileID
    }
}

/// One row in the command bar.
public enum CommandSuggestion: Equatable, Sendable, Identifiable {
    public enum PageSource: Sendable, Equatable {
        case history, bookmark
    }

    case open(URL)
    case search(query: String, engine: SearchEngine)
    case switchToTab(OpenTabInfo)
    /// A page from history or bookmarks.
    case page(url: URL, title: String, source: PageSource)
    /// A query suggested by the search engine.
    case searchSuggestion(query: String, engine: SearchEngine)
    /// A bang search ("!yt cats"). An empty query is a bang being typed: it opens the site or fills in "!trigger ".
    case bang(Bang, query: String)
    /// Text from clipboard history; choosing it copies it again.
    case clipboard(text: String)
    /// Ask the on-device assistant this question.
    case ask(question: String)
    /// One of Wisp's tools, found by name ("quiz", "pomodoro", or "/" for all of them). One that's off offers to
    /// turn itself on.
    case tool(WispTool, ToolStatus = .ready)
    /// A quick answer (time zone, unit or currency); choosing it copies the answer.
    case answer(InlineAnswer)
    /// A page you read whose words match ("Where did I read that?").
    case readPage(PageTextMatch)

    public var id: String {
        switch self {
        case .open(let url): "open:\(url.absoluteString)"
        case .search(let query, _): "search:\(query)"
        case .switchToTab(let info): "tab:\(info.tabID.uuidString)"
        case .page(let url, _, _): "page:\(url.absoluteString)"
        case .searchSuggestion(let query, _): "suggest:\(query)"
        case .bang(let bang, let query): "bang:\(bang.trigger):\(query)"
        case .clipboard(let text): "clip:\(text)"
        case .ask(let question): "ask:\(question)"
        case .tool(let tool, _): "tool:\(tool.rawValue)"
        case .answer(let answer): "answer:\(answer.kind.rawValue):\(answer.result)"
        case .readPage(let match): "read:\(match.url.absoluteString)"
        }
    }
}

/// Everything the command bar can draw from for one query.
public struct CommandSuggestionSources: Sendable {
    /// Tabs in recently-used order, current window first, already filtered to the same profile and mode.
    public var openTabs: [OpenTabInfo]
    /// History matches, best first.
    public var history: [HistoryEntry]
    public var bookmarks: [Bookmark]
    public var searchSuggestions: [String]

    public init(openTabs: [OpenTabInfo], history: [HistoryEntry] = [], bookmarks: [Bookmark] = [],
                searchSuggestions: [String] = []) {
        self.openTabs = openTabs
        self.history = history
        self.bookmarks = bookmarks
        self.searchSuggestions = searchSuggestions
    }
}

/// Builds the command bar's rows. Order: an exact already-open tab ("Switch to Tab"), then what you typed
/// (open or search), then bookmarks, history, other open tabs, and search-engine suggestions.
/// A history or bookmark hit that's already open becomes "Switch to Tab" instead of a duplicate.
/// With bangs on, a known bang ("!yt cats") takes the top row in place of the plain search, and a bang
/// being typed ("!y") lists matching bangs first.
/// With the assistant on, "?question" makes "Ask" the top row in place of the plain search, and text that
/// reads like a question gets an "Ask" row right after the top row.
public enum CommandSuggestionBuilder {
    /// - Parameter bangs: the user's custom bangs, or nil when the bangs feature is off.
    /// - Parameter asks: whether to offer "Ask" rows (the assistant is on and available).
    /// - Parameter detectsQuestions: whether text that reads like a question gets an Ask row too. When false,
    ///   only "?question" asks (the user's "when I ask" setting).
    public static func suggestions(for text: String, sources: CommandSuggestionSources, engine: SearchEngine,
                                   limit: Int = 9, bangs: [Bang]? = nil, asks: Bool = false,
                                   detectsQuestions: Bool = true) -> [CommandSuggestion] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resolved = URLInputResolver.resolve(query) else {
            // Empty input: show recent tabs so the bar doubles as a tab switcher.
            return sources.openTabs.prefix(6).map(CommandSuggestion.switchToTab)
        }

        // "?question" asks the assistant: the Ask row takes the place of the typed row.
        var result: [CommandSuggestion] = []
        var askQuestion: String?
        if asks, query.hasPrefix("?") {
            let rest = query.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
            if !rest.isEmpty {
                askQuestion = rest
                result.append(.ask(question: rest))
            }
        }

        // Bangs: a known one replaces the typed row; a half-typed one adds completion rows on top.
        var bangMatch: BangParser.Match?
        if let bangs, askQuestion == nil {
            if let match = BangParser.match(query, custom: bangs) {
                bangMatch = match
                result.append(.bang(match.bang, query: match.query))
                if match.query.isEmpty {
                    for other in BangParser.completions(for: query, custom: bangs) where other.trigger != match.bang.trigger {
                        result.append(.bang(other, query: ""))
                    }
                }
            } else {
                result += BangParser.completions(for: query, custom: bangs).map { .bang($0, query: "") }
            }
        }

        var openByKey: [String: OpenTabInfo] = [:]
        for info in sources.openTabs.reversed() {
            if let url = info.url { openByKey[URLInputResolver.normalizedKey(url)] = info }
        }

        var seenKeys = Set<String>()
        var seenTabs = Set<UUID>()

        func appendTab(_ info: OpenTabInfo) {
            guard seenTabs.insert(info.tabID).inserted else { return }
            if let url = info.url { seenKeys.insert(URLInputResolver.normalizedKey(url)) }
            result.append(.switchToTab(info))
        }

        func appendPage(_ url: URL, _ title: String, _ source: CommandSuggestion.PageSource) {
            let key = URLInputResolver.normalizedKey(url)
            if let open = openByKey[key] {
                appendTab(open)
            } else if seenKeys.insert(key).inserted {
                result.append(.page(url: url, title: title, source: source))
            }
        }

        // 1–2. Exact open tab, then what was typed (unless a bang or an Ask row already stands for it).
        switch resolved {
        case _ where bangMatch != nil || askQuestion != nil:
            break
        case .url(let url):
            let key = URLInputResolver.normalizedKey(url)
            if let open = openByKey[key] { appendTab(open) }
            seenKeys.insert(key)
            result.append(.open(url))
        case .search(let q):
            result.append(.search(query: q, engine: engine))
        }

        let needle = (bangMatch?.query ?? askQuestion ?? query).lowercased()
        if needle.count >= 2 {
            // 3. Bookmarks (a short in-memory list, so a simple contains match is enough).
            let bookmarkHits = sources.bookmarks.filter {
                $0.title.lowercased().contains(needle) || URLInputResolver.normalizedKey($0.url).lowercased().contains(needle)
            }
            for bookmark in bookmarkHits.prefix(2) { appendPage(bookmark.url, bookmark.displayTitle, .bookmark) }

            // 4. History.
            for entry in sources.history.prefix(5) { appendPage(entry.url, entry.displayTitle, .history) }

            // 5. Other open tabs whose title or address contains the text.
            let tabHits = sources.openTabs.filter { info in
                if info.title.lowercased().contains(needle) { return true }
                guard let url = info.url else { return false }
                return URLInputResolver.normalizedKey(url).lowercased().contains(needle)
            }
            for info in tabHits.prefix(3) { appendTab(info) }
        }

        // 6. Search-engine suggestions, skipping the query itself (and skipped entirely for a bang search,
        // since they'd search the default engine for the "!" text).
        let lowerQuery = query.lowercased()
        let engineSuggestions = bangMatch == nil ? sources.searchSuggestions : []
        for suggestion in engineSuggestions.prefix(4) where suggestion.lowercased() != lowerQuery {
            result.append(.searchSuggestion(query: suggestion, engine: engine))
        }

        // 7. A question gets an Ask row right after the top row (it counts toward the limit like any other).
        if asks, detectsQuestions, askQuestion == nil, bangMatch == nil, AskDetection.isQuestion(query) {
            result.insert(.ask(question: query), at: min(1, result.count))
        }
        return Array(result.prefix(limit))
    }
}
