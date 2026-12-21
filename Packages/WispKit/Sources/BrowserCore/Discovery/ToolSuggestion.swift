import Foundation

/// What the Shell knows about the page in front and the tabs around it, for deciding whether a tool fits.
///
/// Why: suggestions should come from plain facts the window already has (URL, title, whether Reader found an
/// article), so the decision stays pure and testable and costs nothing while idle.
public struct PageFacts: Sendable, Equatable {
    public var url: URL?
    public var title: String
    /// Reader found an article on the page.
    public var isArticle: Bool
    /// The page plays a video (YouTube watch page, a `<video>` the page reported, …).
    public var isVideo: Bool
    /// URLs of the regular (not pinned) tabs in the Space, including this one.
    public var openTabURLs: [URL]

    public init(url: URL?, title: String = "", isArticle: Bool = false, isVideo: Bool = false, openTabURLs: [URL] = []) {
        self.url = url
        self.title = title
        self.isArticle = isArticle
        self.isVideo = isVideo
        self.openTabURLs = openTabURLs
    }

    public var regularTabCount: Int { openTabURLs.count }

    /// Hosts of the open tabs, without "www.".
    public var openTabHosts: [String] { openTabURLs.compactMap(ToolSuggester.site) }

    /// A lecture: a video on a course site, or a video whose title sounds like a class.
    public var isLecture: Bool { ToolSuggester.looksLikeLecture(url: url, title: title, isVideo: isVideo) }

    /// How many open tabs look like product pages (on a store, or with a product-like path).
    public var productTabCount: Int { openTabURLs.filter(ToolSuggester.looksLikeProduct).count }
}

/// One tool offered for the page in front: a short line and a button.
///
/// Why: a value the Shell can show as a calm chip and dismiss by `id`, without knowing why it was picked.
public struct ToolSuggestion: Sendable, Equatable {
    public static let idPrefix = "suggest."

    public var tool: WispTool
    public var message: String
    public var actionTitle: String

    /// The ID dismissals and the cool-down are kept under.
    public var id: String { Self.id(for: tool) }

    public static func id(for tool: WispTool) -> String { idPrefix + tool.rawValue }

    public init(tool: WispTool, message: String, actionTitle: String) {
        self.tool = tool
        self.message = message
        self.actionTitle = actionTitle
    }
}

/// Picks at most one tool to suggest for the page in front.
///
/// Why: the right tool at the right moment (Lecture notes on a lecture, Quiz me on a textbook page, Compare
/// tabs while shopping) is how people find what Wisp can do, but only if it stays rare. So: one suggestion at
/// a time, never for a tool already used or dismissed, the same one at most every 30 minutes, three a day.
/// Tidy Tabs is left out on purpose: `TidyNudge` already offers it once a Space gets crowded.
public enum ToolSuggester {
    public static let coolDown: TimeInterval = 30 * 60
    public static let dailyLimit = 3

    public static func suggestion(for facts: PageFacts, state: DiscoveryState, enabled: (WispTool) -> Bool,
                                  now: Date, place: SpacePlace = .everyday,
                                  calendar: Calendar = .current) -> ToolSuggestion? {
        guard state.suggestionsShown(on: now, calendar: calendar) < dailyLimit else { return nil }
        guard let url = facts.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        func allowed(_ tool: WispTool) -> Bool {
            guard enabled(tool), !state.used.contains(tool) else { return false }
            let id = ToolSuggestion.id(for: tool)
            guard !state.dismissed.contains(id) else { return false }
            if let last = state.lastShown[id], now.timeIntervalSince(last) < coolDown, now >= last { return false }
            return true
        }
        for candidate in candidates(for: facts, url: url, place: place) where allowed(candidate.tool) {
            return candidate
        }
        return nil
    }

    /// Every suggestion that fits the page, best first, before the user's history is applied.
    static func candidates(for facts: PageFacts, url: URL, place: SpacePlace = .everyday) -> [ToolSuggestion] {
        var list: [ToolSuggestion] = []
        if isLocalDevSite(url) {
            list.append(ToolSuggestion(tool: .webInspector, message: "Local site. Open the Web Inspector?",
                                       actionTitle: "Inspect"))
        }
        if facts.isLecture {
            list.append(ToolSuggestion(tool: .lectureNotes,
                                       message: "Watching a lecture? Take notes that jump to the moment.",
                                       actionTitle: "Take notes"))
        }
        if looksLikeProduct(url), facts.productTabCount >= 3 {
            list.append(ToolSuggestion(tool: .compareTabs,
                                       message: "Comparing products? Line them up side by side.",
                                       actionTitle: "Compare tabs"))
        }
        if facts.isArticle {
            let quiz = ToolSuggestion(tool: .quizMe, message: "Studying this? Quiz yourself on it.",
                                      actionTitle: "Quiz me")
            let reader = ToolSuggestion(tool: .reader, message: "Long read. Open it without the clutter?",
                                        actionTitle: "Open in Reader")
            switch place {
            case .study: list += [quiz, reader]
            case .dev: list += [reader]
            case .everyday: list += isLearningSite(url) ? [quiz, reader] : [reader]
            }
        }
        if place == .dev {
            // A dev doesn't want to be told to take lecture notes on a conference talk first.
            list.sort { a, b in a.tool == .webInspector && b.tool != .webInspector }
        }
        return list
    }

    /// localhost, 127.0.0.1, ::1, *.localhost, *.test and *.local: sites someone is building.
    public static func isLocalDevSite(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "[::1]" || host == "::1" || host == "0.0.0.0"
            || host.hasSuffix(".localhost") || host.hasSuffix(".test") || host.hasSuffix(".local")
    }

    // MARK: - Page kinds

    static func site(_ url: URL) -> String? {
        guard var host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    private static func host(_ host: String, isOrUnder domains: [String]) -> Bool {
        domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Course and lecture video sites: a video here is a lecture.
    static let courseSites = ["coursera.org", "edx.org", "khanacademy.org", "ocw.mit.edu", "udemy.com", "ted.com",
                              "panopto.com", "panopto.eu", "kaltura.com", "echo360.org", "echo360.com", "yuja.com",
                              "brightspace.com", "instructure.com", "canvas.net", "skillshare.com", "linkedin.com",
                              "classroom.google.com", "openlearning.com", "futurelearn.com"]

    /// Words in a video's title that say it's a class.
    static let lectureWords = ["lecture", "lesson", "class", "course", "tutorial", "chapter", "unit", "explained",
                               "crash course", "seminar", "module", "intro to", "introduction to", "exam",
                               "how to solve", "worked example", "opencourseware", "professor", "prof"]

    static func looksLikeLecture(url: URL?, title: String, isVideo: Bool) -> Bool {
        guard let url, let site = site(url) else { return false }
        let video = isVideo || LecturePage.isYouTube(url) || isVimeoVideo(url)
        guard video else { return false }
        if host(site, isOrUnder: courseSites) { return true }
        let lowered = title.lowercased()
        return lectureWords.contains { word in
            lowered.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))s?\\b", options: .regularExpression) != nil
        }
    }

    static func isVimeoVideo(_ url: URL) -> Bool {
        guard let site = site(url), site == "vimeo.com" || site == "player.vimeo.com" else { return false }
        return url.pathComponents.contains { $0.count >= 6 && $0.allSatisfy(\.isNumber) }
    }

    /// Encyclopedias, textbooks and school sites: pages worth quizzing yourself on.
    static let learningSites = ["wikipedia.org", "britannica.com", "khanacademy.org", "libretexts.org", "openstax.org",
                                "sparknotes.com", "cliffsnotes.com", "investopedia.com", "plato.stanford.edu",
                                "ncbi.nlm.nih.gov", "nature.com", "sciencedirect.com", "jstor.org", "byjus.com",
                                "chem.libretexts.org", "math.libretexts.org", "mathsisfun.com", "physicsclassroom.com",
                                "biologydictionary.net", "simplypsychology.org", "history.com", "scholarpedia.org",
                                "wikibooks.org", "w3schools.com", "developer.mozilla.org", "geeksforgeeks.org"]

    static func isLearningSite(_ url: URL) -> Bool {
        guard let site = site(url) else { return false }
        if site.hasSuffix(".edu") || site.contains(".edu.") || site.contains(".ac.") || site.hasSuffix(".ac.uk") { return true }
        return host(site, isOrUnder: learningSites)
    }

    /// Stores whose pages are mostly products.
    static let storeSites = ["amazon.com", "amazon.co.uk", "amazon.ca", "amazon.de", "amazon.in", "ebay.com",
                             "bestbuy.com", "walmart.com", "target.com", "etsy.com", "newegg.com", "bhphotovideo.com",
                             "aliexpress.com", "ikea.com", "costco.com", "homedepot.com", "wayfair.com", "argos.co.uk",
                             "currys.co.uk", "backmarket.com", "rei.com", "zalando.com", "asos.com"]

    /// Path parts that mark a product page on most shops.
    static let productPathMarkers = ["/dp/", "/gp/product/", "/product/", "/products/", "/p/", "/item/", "/itm/",
                                     "/ip/", "/listing/", "/site/"]

    static func looksLikeProduct(_ url: URL) -> Bool {
        guard let site = site(url) else { return false }
        let path = url.path(percentEncoded: false).lowercased()
        let productPath = productPathMarkers.contains { path.contains($0) }
        if host(site, isOrUnder: storeSites) {
            let isSearch = path == "/s" || path.hasPrefix("/s/") || path.hasPrefix("/search") || path.hasPrefix("/sch/")
            return productPath || (path.count > 1 && !isSearch)
        }
        return productPath && path.count > 8
    }
}
