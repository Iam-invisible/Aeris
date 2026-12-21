import Foundation

/// The sections of the Settings window, in sidebar order.
public enum SettingsPane: String, CaseIterable, Sendable, Identifiable {
    case general, appearance, tabs, shortcuts, spaces, search, tools, passwords, privacy, extensions, performance, importing

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .general: "General"
        case .appearance: "Appearance"
        case .tabs: "Tabs"
        case .shortcuts: "Shortcuts"
        case .spaces: "Spaces"
        case .search: "Search"
        case .tools: "Tools"
        case .passwords: "Passwords"
        case .privacy: "Privacy & Shields"
        case .extensions: "Extensions"
        case .performance: "Speed & Memory"
        case .importing: "Import"
        }
    }

    /// An SF Symbol name.
    public var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .tabs: "square.on.square"
        case .shortcuts: "command"
        case .spaces: "square.stack.3d.up"
        case .search: "magnifyingglass"
        case .tools: "bolt"
        case .passwords: "key"
        case .privacy: "shield.lefthalf.filled"
        case .extensions: "puzzlepiece.extension"
        case .performance: "gauge.with.dots.needle.67percent"
        case .importing: "square.and.arrow.down"
        }
    }
}

/// One setting the Settings search can find.
public struct SettingsEntry: Sendable, Equatable, Identifiable {
    public var id: String { "\(pane.rawValue).\(title)" }
    public var title: String
    public var pane: SettingsPane
    /// Other words people might type for it ("dark" finds Appearance).
    public var keywords: [String]
    /// The tool to open on the Tools page.
    public var tool: SettingsTool?

    public init(_ title: String, _ pane: SettingsPane, tool: SettingsTool? = nil, keywords: [String] = []) {
        self.title = title
        self.pane = pane
        self.tool = tool
        self.keywords = keywords
    }
}

/// Every searchable setting, so typing in Settings' search field finds a setting by name or by a word
/// people use for it. Pure, so the matching is unit-tested; the Settings window shows the results.
/// When you add a setting to the Settings window, add it here too.
public enum SettingsCatalog {
    public static let entries: [SettingsEntry] = [
        SettingsEntry("Default browser", .general, keywords: ["default", "links", "open"]),
        SettingsEntry("Handoff to iPhone", .general, keywords: ["iphone", "ipad", "continuity", "handoff", "continue"]),
        SettingsEntry("Reopen tabs from last time", .general, keywords: ["restore", "session", "startup", "launch"]),
        SettingsEntry("Open links from other apps", .general, keywords: ["external", "links", "routing"]),
        SettingsEntry("Link routing rules", .general, keywords: ["route", "site", "space", "rules"]),
        SettingsEntry("Remove downloads from the list", .general, keywords: ["downloads", "history", "clear", "files"]),
        SettingsEntry("Set up \(Brand.name) again", .general, keywords: ["onboarding", "welcome", "setup", "tour"]),
        SettingsEntry("Tab layout", .appearance, keywords: ["sidebar", "compact", "left", "right", "top", "bottom", "vertical"]),
        SettingsEntry("Tab islands and interactive previews", .appearance, keywords: ["hover", "same site", "group", "transitions", "slide"]),
        SettingsEntry("Arrange full sidebar", .appearance, keywords: ["widen", "expand", "controls", "reorder", "dynamic"]),
        SettingsEntry("Start page", .appearance, keywords: ["wallpaper", "weather", "tasks", "recent", "calendar", "widgets", "new tab"]),
        SettingsEntry("Tint the window to match the page", .appearance, keywords: ["adaptive", "color", "colour"]),
        SettingsEntry("Light or dark", .appearance, keywords: ["dark mode", "light", "theme", "appearance", "night"]),
        SettingsEntry("Paper for each place", .appearance, keywords: ["paper", "places", "study", "dev", "student", "notebook", "highlighter", "look"]),
        SettingsEntry("Compact sidebar", .appearance, keywords: ["slim", "narrow", "icons", "favicons", "small", "thin", "strip", "sidebar", "tabs"]),
        SettingsEntry("Borderless", .appearance, keywords: ["border", "margin", "edge", "full", "frame", "corners", "gap", "edge to edge"]),
        SettingsEntry("Lightweight Mode", .appearance, keywords: ["glass", "blur", "transparency", "memory", "battery"]),
        SettingsEntry("Animations", .appearance, keywords: ["motion", "calm", "snappy", "reduce", "springs"]),
        SettingsEntry("Control-Tab switches to", .tabs, keywords: ["shortcut", "ctrl", "control", "recent", "keyboard"]),
        SettingsEntry("Archive unused tabs", .tabs, keywords: ["auto", "archive", "close", "clean"]),
        SettingsEntry("Open links from pinned tabs in Peek", .tabs, keywords: ["peek", "pinned", "preview"]),
        SettingsEntry("Shortcut set", .shortcuts, keywords: ["keyboard", "arc", "chrome", "safari", "preset", "keys"]),
        SettingsEntry("Change a shortcut", .shortcuts, keywords: ["keyboard", "rebind", "custom", "hotkey", "key"]),
        SettingsEntry("Spaces", .spaces, keywords: ["profiles", "work", "personal", "isolate", "cookies", "logins", "icon", "color"]),
        SettingsEntry("Search engine", .search, keywords: ["google", "duckduckgo", "kagi", "bing", "brave", "ecosia", "startpage"]),
        SettingsEntry("Search suggestions", .search, keywords: ["suggest", "autocomplete", "privacy"]),
        // The old pages' names, for people who remember them.
        SettingsEntry("All tools", .tools, keywords: ["features", "power tools", "study", "switch", "turn on", "turn off", "enable", "disable"]),
        SettingsEntry("Side apps", .tools, tool: .feature(.sideApps), keywords: ["sidebar", "dock", "chat", "mail", "panel", "bar"]),
        SettingsEntry("Reader", .tools, tool: .feature(.reader), keywords: ["reading", "article", "clutter", "font", "text size", "sepia"]),
        SettingsEntry("Dark mode for websites", .tools, tool: .feature(.darkMode), keywords: ["dark reader", "night", "dark pages", "invert"]),
        SettingsEntry("Translate pages", .tools, tool: .feature(.translate), keywords: ["translation", "language", "foreign"]),
        SettingsEntry("Screenshots", .tools, tool: .feature(.screenshots), keywords: ["capture", "screen shot", "annotate", "markup", "full page"]),
        SettingsEntry("Audio and picture in picture", .tools, tool: .feature(.media), keywords: ["mute", "sound", "pip", "video", "media", "volume", "mixer", "quieter", "louder"]),
        SettingsEntry("Assistant", .tools, tool: .feature(.assistant), keywords: ["ai", "apple intelligence", "summarize", "summary", "chat", "ask"]),
        SettingsEntry("Chat answers from", .tools, tool: .feature(.assistant), keywords: ["assistant", "claude", "anthropic", "chatgpt", "openai", "codex", "apple intelligence", "model", "ai"]),
        SettingsEntry("Assistant orb", .tools, tool: .feature(.assistant), keywords: ["assistant", "corner", "jelly", "blob", "bubble", "animation", "glow"]),
        SettingsEntry("Tab names", .tools, tool: .feature(.assistant), keywords: ["assistant", "rename", "title", "short", "automatic"]),
        SettingsEntry("Download names", .tools, tool: .feature(.assistant), keywords: ["assistant", "rename", "file", "automatic"]),
        SettingsEntry("Page summaries", .tools, tool: .feature(.assistant), keywords: ["assistant", "summarize", "reader", "automatic"]),
        SettingsEntry("Questions about a page", .tools, tool: .feature(.assistant), keywords: ["assistant", "ask", "chat"]),
        SettingsEntry("Questions in the command bar", .tools, tool: .feature(.assistant), keywords: ["assistant", "ask", "question mark"]),
        SettingsEntry("Ask in the bar", .tools, tool: .feature(.askBar), keywords: ["assistant", "ask", "glow", "command bar", "search bar", "answer"]),
        SettingsEntry("Tidy tabs", .tools, tool: .feature(.assistant), keywords: ["assistant", "group", "organize", "crowded", "automatic"]),
        SettingsEntry("Compare tabs", .tools, tool: .feature(.assistant), keywords: ["assistant", "products", "side by side", "table", "shopping"]),
        SettingsEntry("Bangs", .search, keywords: ["!", "shortcut", "site search", "keyword", "duckduckgo"]),
        SettingsEntry("Your bangs", .search, keywords: ["custom", "add", "shortcut", "keyword"]),
        SettingsEntry("Boosts", .tools, tool: .feature(.boosts), keywords: ["customize", "css", "zap", "hide", "style", "font", "restyle"]),
        SettingsEntry("Mods", .tools, tool: .feature(.mods), keywords: ["opera gx", "gx", "mod", "theme", "filter", "shader", "sounds", "keyboard sounds",
                                                    "typing sounds", "music", "ambience", "rain", "brown noise", "grayscale", "retro"]),
        SettingsEntry("Focus mode", .tools, tool: .feature(.focus), keywords: ["distraction", "block", "timer", "pomodoro", "concentrate"]),
        SettingsEntry("Distracting sites", .tools, tool: .feature(.focus), keywords: ["block", "focus", "youtube", "social"]),
        SettingsEntry("Daily site limits", .tools, tool: .feature(.focus), keywords: ["time", "limit", "screen time", "minutes", "youtube", "focus"]),
        SettingsEntry("Page watch", .tools, tool: .feature(.pageWatch), keywords: ["price", "track", "notify", "alert", "change", "stock", "monitor"]),
        SettingsEntry("Web apps", .tools, tool: .feature(.webApps), keywords: ["pwa", "dock", "app", "install", "standalone"]),
        SettingsEntry("Spotify mini player", .tools, tool: .feature(.miniPlayer), keywords: ["music", "spotify", "song", "vinyl", "now playing", "player"]),
        SettingsEntry("Notes", .tools, tool: .feature(.notes), keywords: ["scratchpad", "notepad", "jot", "highlights"]),
        SettingsEntry("Clipboard history", .tools, tool: .feature(.notes), keywords: ["copy", "paste", "clipboard", "copied"]),
        SettingsEntry("Highlights", .tools, tool: .feature(.notes), keywords: ["highlight", "highlighter", "mark", "annotate", "quote"]),
        SettingsEntry("Peek a link when you press and hold it", .tabs, keywords: ["peek", "long press", "hold", "preview", "link"]),
        SettingsEntry("Float playing videos when you switch tabs", .tools, tool: .feature(.media), keywords: ["picture in picture", "pip", "video", "float"]),
        SettingsEntry("Pause other tabs when one starts playing", .tools, tool: .feature(.media), keywords: ["audio", "media", "pause", "sound", "one at a time"]),
        SettingsEntry("Continue where you left off", .tools, tool: .helper(.readingPositions), keywords: ["reading", "scroll", "position", "resume", "progress"]),
        SettingsEntry("Select text in images", .tools, tool: .helper(.liveText), keywords: ["live text", "ocr", "image", "video", "copy text"]),
        SettingsEntry("Put back text you typed", .privacy, keywords: ["typed", "form", "draft", "lost", "crash", "restore", "text"]),
        SettingsEntry("Search the words on pages you've read", .privacy, keywords: ["where did i read", "full text", "page search", "remember", "history"]),
        SettingsEntry("Rewind", .tools, tool: .helper(.rewind), keywords: ["time machine", "go back", "restore", "undo", "lost tabs", "session", "history", "timeline"]),
        SettingsEntry("Ideas you know", .tools, tool: .helper(.knownIdeas), keywords: ["study", "known", "learned", "underline", "new ideas", "concepts", "familiar", "remember"]),
        SettingsEntry("Cite this page", .tools, tool: .helper(.citations), keywords: ["study", "citation", "cite", "apa", "mla", "chicago", "bibliography", "reference"]),
        SettingsEntry("Find due dates", .tools, tool: .helper(.dueDates), keywords: ["study", "due", "deadline", "assignment", "canvas", "classroom", "reminders", "calendar", "syllabus"]),
        SettingsEntry("Answers as you type", .search, keywords: ["time zone", "units", "convert", "currency", "calculator", "answers"]),
        SettingsEntry("Quiz me", .tools, tool: .feature(.quiz), keywords: ["flashcards", "cards", "quiz", "study", "review", "spaced repetition", "anki", "deck"]),
        SettingsEntry("Explain simply", .tools, tool: .feature(.explainSimply), keywords: ["study", "explain", "simple", "define", "terms", "understand", "eli5"]),
        SettingsEntry("Lecture mode", .tools, tool: .feature(.lectureMode), keywords: ["study", "video", "youtube", "notes", "timestamp", "speed", "playback", "transcript"]),
        SettingsEntry("Study sessions", .tools, tool: .feature(.studySessions), keywords: ["pomodoro", "timer", "break", "focus", "study", "weekly", "hours"]),
        SettingsEntry("School hours", .tools, tool: .feature(.studySessions), keywords: ["study", "school", "schedule", "limits", "days", "times", "class"]),
        SettingsEntry("Saved passwords", .passwords, keywords: ["logins", "accounts", "keychain", "autofill", "sign in"]),
        SettingsEntry("Verification codes", .passwords, keywords: ["2fa", "two factor", "totp", "authenticator", "otp", "mfa"]),
        SettingsEntry("Weak and reused passwords", .passwords, keywords: ["security", "strength", "duplicate", "audit"]),
        SettingsEntry("Import passwords", .passwords, keywords: ["csv", "1password", "bitwarden", "lastpass", "chrome", "migrate"]),
        SettingsEntry("Export passwords", .passwords, keywords: ["csv", "backup", "download"]),
        SettingsEntry("Never saved for these sites", .passwords, keywords: ["never", "exceptions", "blocked"]),
        SettingsEntry("Shields", .privacy, keywords: ["ads", "ad blocker", "trackers", "block", "tracking"]),
        SettingsEntry("Hide cookie banners", .privacy, keywords: ["cookies", "consent", "gdpr", "popups"]),
        SettingsEntry("Clean links", .privacy, keywords: ["utm", "tracking", "parameters", "fbclid"]),
        SettingsEntry("Global Privacy Control", .privacy, keywords: ["gpc", "do not track", "do not sell", "sell", "share my data", "opt out"]),
        SettingsEntry("HTTPS-only", .privacy, keywords: ["secure", "http", "encryption", "ssl"]),
        SettingsEntry("Fraud warnings", .privacy, keywords: ["phishing", "malware", "safe browsing", "dangerous"]),
        SettingsEntry("Touch ID lock", .privacy, keywords: ["lock", "touch id", "password", "private window", "space", "hide", "unlock"]),
        SettingsEntry("Forget when closed", .privacy, keywords: ["forget", "auto delete", "cookies", "sign out", "close", "site data", "history"]),
        SettingsEntry("Proxy", .privacy, keywords: ["proxy", "socks", "tor", "http proxy", "ip address", "space"]),
        SettingsEntry("Security per site", .privacy, keywords: ["hardened", "lockdown", "lockdown mode", "jit", "security", "exploit", "harden"]),
        SettingsEntry("Site permissions", .privacy, keywords: ["camera", "microphone", "mic", "location", "allow", "block", "permission"]),
        SettingsEntry("Proton VPN", .privacy, keywords: ["vpn", "proton", "ip address", "location", "public wifi", "tunnel"]),
        SettingsEntry("Panic button", .privacy, keywords: ["panic", "hide", "boss key", "f12", "quick hide", "cover"]),
        SettingsEntry("Clean up", .privacy, keywords: ["cache", "cookies", "clear", "browsing data", "site data", "storage", "cleaner", "sign out"]),
        SettingsEntry("Weekly privacy card", .privacy, keywords: ["stats", "share", "trackers", "blocked", "image"]),
        SettingsEntry("Sites with Shields off", .privacy, keywords: ["exceptions", "allow list", "allowlist", "whitelist"]),
        SettingsEntry("Extensions", .extensions, keywords: ["chrome web store", "add-ons", "addons", "plugins"]),
        SettingsEntry("Check for extension updates", .extensions, keywords: ["update", "version"]),
        SettingsEntry("Load unpacked extension", .extensions, keywords: ["developer", "folder", "unpacked"]),
        SettingsEntry("Put inactive tabs to sleep", .performance, keywords: ["sleep", "memory", "ram", "suspend", "discard"]),
        SettingsEntry("Open pages faster", .performance, keywords: ["prefetch", "preload", "preconnect", "speed"]),
        SettingsEntry("Memory budget", .performance, keywords: ["memory", "ram", "limit", "gauge", "gb"]),
        SettingsEntry("Save battery when unplugged", .performance, keywords: ["battery", "power", "autoplay", "energy"]),
        SettingsEntry("Import from another browser", .importing, keywords: ["chrome", "safari", "arc", "firefox", "brave", "edge",
                                                                         "bookmarks", "history", "migrate", "switch"]),
        SettingsEntry("Import a bookmarks file", .importing, keywords: ["html", "export", "file", "bookmarks"]),
    ]

    /// Settings matching every word typed (each word must start a word of the title, a keyword or the
    /// section's name). Titles that start with the text come first, then titles that contain the words, then
    /// keyword matches. Empty text finds nothing.
    public static func search(_ text: String, in entries: [SettingsEntry] = entries) -> [SettingsEntry] {
        let words = tokens(text)
        guard !words.isEmpty else { return [] }
        func matchesAll(_ haystack: [String]) -> Bool {
            words.allSatisfy { word in haystack.contains { $0.hasPrefix(word) } }
        }
        let query = normalized(text.trimmingCharacters(in: .whitespaces))
        let ranked: [(rank: Int, offset: Int, entry: SettingsEntry)] = entries.enumerated().compactMap { offset, entry in
            let title = tokens(entry.title)
            guard matchesAll(title + tokens(([entry.pane.displayName] + entry.keywords).joined(separator: " "))) else {
                return nil
            }
            let rank = normalized(entry.title).hasPrefix(query) ? 0 : matchesAll(title) ? 1 : 2
            return (rank, offset, entry)
        }
        return ranked.sorted { ($0.rank, $0.offset) < ($1.rank, $1.offset) }.map(\.entry)
    }

    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func tokens(_ text: String) -> [String] {
        normalized(text).components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}
