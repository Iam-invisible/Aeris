import Foundation

/// Groups tools for the command bar's "/" list, in the order the list shows them.
///
/// Why: a flat list of 30 tools is hard to scan; grouped by what they're for (study first, since Wisp is made for
/// students) it reads like a menu.
public enum WispToolCategory: String, CaseIterable, Codable, Sendable {
    case study, page, tabs, focus, media, privacy, dev, browser

    public var title: String {
        switch self {
        case .study: "Study"
        case .page: "This page"
        case .tabs: "Tabs"
        case .focus: "Focus"
        case .media: "Sound and video"
        case .privacy: "Privacy"
        case .dev: "Dev"
        case .browser: Brand.name
        }
    }
}

/// A user-facing tool people can find by name: from the command bar, a suggestion or a first-use hint.
///
/// Why: Wisp has many tools that live in menus and side panels, and people don't find them. One list with
/// friendly titles and the words students actually type ("flashcards", "pomodoro", "side by side") lets the
/// command bar find any of them. Pure data: the Shell maps each case to its action.
public enum WispTool: String, CaseIterable, Codable, Sendable, Identifiable {
    // Study
    case quizMe, reviewCards, lectureNotes, studySession, summarize, askAssistant, citePage, dueDates, highlights, newIdeas
    // This page
    case reader, translate, darkPages, screenshot, pageWatch, boosts, calmPresets, notes, discreetChat, discreetNotes, webApp, sideApp
    // Tabs
    case splitView, compareTabs, tidyTabs, newTabFolder, newSpace, tabOverview, archivedTabs, rewind
    // Focus
    case focus, siteLimits
    // Sound and video
    case soundMixer, pictureInPicture, miniPlayer
    // Privacy
    case shields, privacyCard, cleanUp, panic, vpn
    // Dev
    case webInspector, hardReload, copyMarkdownLink
    // Wisp
    case history, downloads, activityMonitor, settings, mods

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .quizMe: "Quiz me on this page"
        case .reviewCards: "Review cards"
        case .lectureNotes: "Lecture notes"
        case .studySession: "Start a study session"
        case .summarize: "Summarize this page"
        case .askAssistant: "Ask the assistant"
        case .citePage: "Cite this page"
        case .dueDates: "Find due dates"
        case .highlights: "Highlights"
        case .newIdeas: "What's new to me here"
        case .reader: "Reader"
        case .translate: "Translate this page"
        case .darkPages: "Dark mode for websites"
        case .screenshot: "Take a screenshot"
        case .pageWatch: "Watch part of this page"
        case .boosts: "Boost this site"
        case .calmPresets: "Calm presets"
        case .notes: "Notes"
        case .discreetChat: "Discreet chat"
        case .discreetNotes: "Discreet notes"
        case .webApp: "Make a web app"
        case .sideApp: "Add to side apps"
        case .splitView: "Split view"
        case .compareTabs: "Compare tabs"
        case .tidyTabs: "Tidy tabs"
        case .newTabFolder: "New tab folder"
        case .newSpace: "New Space"
        case .tabOverview: "Show all tabs"
        case .archivedTabs: "Archived tabs"
        case .rewind: "Rewind"
        case .focus: "Focus"
        case .siteLimits: "Daily site limits"
        case .soundMixer: "Sound mixer"
        case .pictureInPicture: "Picture in picture"
        case .miniPlayer: "Spotify mini player"
        case .shields: "Shields for this site"
        case .privacyCard: "Weekly privacy card"
        case .cleanUp: "Clean up"
        case .panic: "Panic button"
        case .vpn: "Proton VPN"
        case .mods: "Mods"
        case .webInspector: "Web Inspector"
        case .hardReload: "Reload without cache"
        case .copyMarkdownLink: "Copy as Markdown link"
        case .history: "History"
        case .downloads: "Downloads"
        case .activityMonitor: "Activity Monitor"
        case .settings: "Settings"
        }
    }

    public var subtitle: String {
        switch self {
        case .quizMe: "Turn this page into flashcards and a quiz"
        case .reviewCards: "Go over the cards that are due today"
        case .lectureNotes: "Notes stamped with the video's time"
        case .studySession: "Work and break timers that block distractions"
        case .summarize: "The page in a few lines"
        case .askAssistant: "Ask about this page, or ask \(Brand.name) to do something"
        case .citePage: "APA, MLA or Chicago, copied in one click"
        case .dueDates: "Assignments on this page, into Reminders or Calendar"
        case .highlights: "Everything you highlighted, by page"
        case .newIdeas: "Step through the ideas on this page you haven't met"
        case .reader: "Just the text, no ads or clutter"
        case .translate: "Read this page in your language"
        case .darkPages: "Make bright websites dark"
        case .screenshot: "Capture part of the page and mark it up"
        case .pageWatch: "Get told when a price or a grade changes"
        case .boosts: "Hide parts of a site, change its font and colors"
        case .calmPresets: "Quieter versions of busy sites"
        case .notes: "Notes for this site and a scratchpad"
        case .discreetChat: "A small, see-through chat over the page"
        case .discreetNotes: "Small, see-through notes over the page"
        case .webApp: "Give this site its own Dock app"
        case .splitView: "Two pages side by side"
        case .compareTabs: "Line up products or sources in one table"
        case .tidyTabs: "Sort your tabs into folders"
        case .newTabFolder: "Keep a project's tabs together"
        case .newSpace: "A Space for each class or project"
        case .tabOverview: "Every tab in this Space at a glance"
        case .archivedTabs: "Tabs \(Brand.name) put away for you"
        case .rewind: "Go back to your tabs as they were"
        case .focus: "Just the page, and distracting sites blocked"
        case .siteLimits: "A daily time limit for any site"
        case .soundMixer: "Set each tab's volume"
        case .pictureInPicture: "Keep the video playing on top"
        case .miniPlayer: "Play, skip and scrub from the sidebar"
        case .sideApp: "Keep this site one click away, beside any page"
        case .shields: "Ads and trackers blocked on this site"
        case .privacyCard: "What \(Brand.name) blocked for you this week"
        case .cleanUp: "Clear cache, cookies and site data"
        case .panic: "Hide every tab in a blink, and bring them back"
        case .vpn: "Turn the VPN on or off for your whole Mac"
        case .mods: "Page styles, filters, sounds and ambience"
        case .webInspector: "Elements, console and network for this page"
        case .hardReload: "Fetch everything fresh from the server"
        case .copyMarkdownLink: "[Title](url) for docs, issues and notes"
        case .history: "Pages you've visited"
        case .downloads: "Files you've downloaded"
        case .activityMonitor: "Which tabs use memory and energy"
        case .settings: "Make \(Brand.name) yours"
        }
    }

    /// Other words people type for this tool. Lowercase; matched by prefix.
    public var keywords: [String] {
        switch self {
        case .quizMe: ["quiz", "test", "flashcards", "cards", "study", "practice", "exam", "revise", "questions"]
        case .reviewCards: ["flashcards", "cards", "review", "revise", "spaced repetition", "study", "deck", "memorize"]
        case .lectureNotes: ["lecture", "video", "notes", "youtube", "timestamp", "transcript", "class", "speed"]
        case .studySession: ["study", "pomodoro", "timer", "focus", "session", "homework", "block", "break"]
        case .summarize: ["summary", "tldr", "tl;dr", "short", "gist", "assistant", "ai"]
        case .askAssistant: ["ask", "assistant", "ai", "chat", "question", "help", "explain"]
        case .citePage: ["cite", "citation", "reference", "bibliography", "apa", "mla", "chicago", "works cited", "source"]
        case .dueDates: ["due", "deadline", "assignment", "homework", "canvas", "classroom", "syllabus", "reminder", "calendar"]
        case .highlights: ["highlight", "highlighter", "marked", "quotes", "annotations"]
        case .newIdeas: ["ideas", "new", "concepts", "known", "learned", "familiar", "skim", "terms"]
        case .reader: ["read", "reading", "article", "clean", "clutter", "text", "ads"]
        case .translate: ["translate", "language", "spanish", "french", "english"]
        case .darkPages: ["dark", "night", "theme", "eyes"]
        case .screenshot: ["screenshot", "capture", "snip", "image", "picture"]
        case .pageWatch: ["watch", "track", "price", "change", "alert", "grade", "notify"]
        case .boosts: ["boost", "style", "css", "font", "hide", "customize"]
        case .calmPresets: ["calm", "quiet", "distraction", "shorts", "feed", "comments"]
        case .discreetChat: ["discreet", "small", "mini", "transparent", "see-through", "float", "tiny", "assistant"]
        case .discreetNotes: ["discreet", "small", "mini", "transparent", "see-through", "float", "tiny", "sticky"]
        case .notes: ["notes", "scratchpad", "clipboard", "write", "jot"]
        case .webApp: ["app", "dock", "install", "pwa"]
        case .splitView: ["split", "side by side", "two pages", "compare"]
        case .compareTabs: ["compare", "table", "products", "shopping", "sources", "versus", "vs"]
        case .tidyTabs: ["tidy", "organize", "clean up", "sort", "folders", "mess"]
        case .newTabFolder: ["folder", "group", "project"]
        case .newSpace: ["space", "class", "course", "subject", "workspace", "profile"]
        case .tabOverview: ["overview", "all tabs", "grid", "expose"]
        case .archivedTabs: ["archive", "closed", "old tabs", "put away"]
        case .rewind: ["time machine", "go back", "undo", "restore", "lost", "closed", "session", "timeline", "yesterday"]
        case .focus: ["focus", "block", "distraction", "zen", "concentrate"]
        case .siteLimits: ["limit", "time", "screen time", "block", "youtube", "tiktok"]
        case .soundMixer: ["sound", "volume", "audio", "mute", "mixer"]
        case .pictureInPicture: ["pip", "picture", "video", "float", "pop out"]
        case .miniPlayer: ["spotify", "music", "player", "song"]
        case .sideApp: ["side", "panel", "messenger", "chat", "whatsapp", "discord", "dock", "opera"]
        case .shields: ["ads", "block", "trackers", "adblock", "shields", "cookies"]
        case .privacyCard: ["privacy", "blocked", "stats", "trackers"]
        case .cleanUp: ["clean", "cleaner", "clear", "cache", "cookies", "browsing data", "site data", "storage",
                        "space", "junk", "free up", "sign out", "delete", "soul", "wholesome"]
        case .panic: ["panic", "hide", "boss", "boss key", "quick hide", "emergency", "cover", "teacher", "parents"]
        case .vpn: ["vpn", "proton", "ip", "ip address", "location", "country", "public wifi", "wi-fi", "hide ip", "tunnel"]
        case .mods: ["mods", "mod", "opera gx", "gx", "theme", "filter", "shader", "sounds", "keyboard sounds", "typing", "music",
                     "ambience", "rain", "brown noise", "white noise", "grayscale", "retro", "neon"]
        case .webInspector: ["inspect", "inspector", "devtools", "dev tools", "console", "elements", "network", "debug"]
        case .hardReload: ["reload", "refresh", "cache", "hard reload", "empty cache"]
        case .copyMarkdownLink: ["markdown", "link", "copy", "md", "url"]
        case .history: ["history", "visited", "past"]
        case .downloads: ["downloads", "files"]
        case .activityMonitor: ["memory", "ram", "slow", "energy", "battery", "cpu"]
        case .settings: ["settings", "preferences", "options"]
        }
    }

    public var category: WispToolCategory {
        switch self {
        case .quizMe, .reviewCards, .lectureNotes, .studySession, .summarize, .askAssistant, .citePage, .dueDates,
             .highlights, .newIdeas: .study
        case .reader, .translate, .darkPages, .screenshot, .pageWatch, .boosts, .calmPresets, .notes,
             .discreetChat, .discreetNotes, .webApp, .sideApp: .page
        case .splitView, .compareTabs, .tidyTabs, .newTabFolder, .newSpace, .tabOverview, .archivedTabs, .rewind: .tabs
        case .focus, .siteLimits: .focus
        case .soundMixer, .pictureInPicture, .miniPlayer: .media
        case .shields, .privacyCard, .cleanUp, .panic, .vpn: .privacy
        case .webInspector, .hardReload, .copyMarkdownLink: .dev
        case .history, .downloads, .activityMonitor, .settings, .mods: .browser
        }
    }

    /// The feature switch that has to be on for the tool to exist (nil: always there).
    public var requiredFeature: BrowserFeature? {
        switch self {
        case .quizMe, .reviewCards: .quiz
        case .lectureNotes: .lectureMode
        case .studySession: .studySessions
        case .summarize, .askAssistant, .discreetChat, .compareTabs, .tidyTabs: .assistant
        case .reader: .reader
        case .translate: .translate
        case .darkPages: .darkMode
        case .screenshot: .screenshots
        case .pageWatch: .pageWatch
        case .boosts, .calmPresets: .boosts
        case .notes, .discreetNotes: .notes
        case .webApp: .webApps
        case .sideApp: .sideApps
        case .focus, .siteLimits: .focus
        case .soundMixer, .pictureInPicture: .media
        case .miniPlayer: .miniPlayer
        case .vpn: .vpn
        case .mods: .mods
        case .webInspector, .hardReload, .copyMarkdownLink, .citePage, .dueDates, .newIdeas: nil
        case .highlights: .notes
        case .splitView, .newTabFolder, .newSpace, .tabOverview, .archivedTabs, .rewind, .shields, .privacyCard, .cleanUp, .panic,
             .history, .downloads, .activityMonitor, .settings: nil
        }
    }

    /// Every feature switch the tool needs, including the Assistant for study tools that run on it.
    public var requiredFeatures: [BrowserFeature] {
        guard let feature = requiredFeature else { return [] }
        return feature.needsAssistant ? [feature, .assistant] : [feature]
    }

    /// Whether it only makes sense with a web page in front (not the start page or an app page).
    public var needsPage: Bool {
        switch self {
        case .quizMe, .lectureNotes, .summarize, .citePage, .dueDates, .newIdeas, .reader, .translate, .screenshot, .pageWatch, .boosts,
             .webApp, .sideApp, .splitView, .pictureInPicture, .shields, .webInspector, .hardReload, .copyMarkdownLink: true
        default: false
        }
    }

    /// An SF Symbol name; the Shell may draw a Wisp icon instead.
    public var symbol: String {
        switch self {
        case .quizMe: "rectangle.on.rectangle.angled"
        case .reviewCards: "rectangle.stack"
        case .lectureNotes: "play.rectangle"
        case .studySession: "timer"
        case .summarize: "text.alignleft"
        case .askAssistant: "sparkles"
        case .citePage: "quote.opening"
        case .dueDates: "calendar.badge.clock"
        case .highlights: "highlighter"
        case .newIdeas: "lightbulb"
        case .reader: "text.page"
        case .translate: "translate"
        case .darkPages: "circle.lefthalf.filled"
        case .screenshot: "camera.viewfinder"
        case .pageWatch: "eye"
        case .boosts: "paintbrush"
        case .calmPresets: "leaf"
        case .notes: "note.text"
        case .discreetChat: "bubble.left.and.text.bubble.right"
        case .discreetNotes: "square.dashed"
        case .webApp: "app.badge"
        case .sideApp: "sidebar.right"
        case .splitView: "rectangle.split.2x1"
        case .compareTabs: "tablecells"
        case .tidyTabs: "wand.and.stars"
        case .newTabFolder: "folder.badge.plus"
        case .newSpace: "square.stack.3d.up"
        case .tabOverview: "square.grid.2x2"
        case .archivedTabs: "archivebox"
        case .rewind: "clock.arrow.trianglehead.counterclockwise.rotate.90"
        case .focus: "moon.circle"
        case .siteLimits: "hourglass"
        case .soundMixer: "slider.vertical.3"
        case .pictureInPicture: "pip"
        case .miniPlayer: "music.note"
        case .shields: "shield"
        case .privacyCard: "chart.bar"
        case .cleanUp: "wind"
        case .panic: "eye.slash"
        case .vpn: "network.badge.shield.half.filled"
        case .mods: "paintpalette"
        case .webInspector: "hammer"
        case .hardReload: "arrow.clockwise"
        case .copyMarkdownLink: "link"
        case .history: "clock"
        case .downloads: "arrow.down.circle"
        case .activityMonitor: "gauge.with.dots.needle.33percent"
        case .settings: "gearshape"
        }
    }

    /// Whether every feature it needs is on.
    public func isAvailable(enabledFeatures: Set<BrowserFeature>) -> Bool {
        requiredFeatures.allSatisfy(enabledFeatures.contains)
    }
}
