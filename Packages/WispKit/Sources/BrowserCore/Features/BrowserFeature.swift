import Foundation

/// A feature the user can switch off in Settings ▸ Tools or setup. Every feature is on by default but
/// creates nothing until it's used; switching one off also hides its menus and buttons. Opt-in features
/// (`isOptIn`) start off instead.
public enum BrowserFeature: String, Codable, CaseIterable, Sendable, Identifiable {
    case reader, darkMode, translate, screenshots, media, passwords, bangs, boosts, focus, webApps, notes, pageWatch, miniPlayer, sideApps, vpn, mods,
         assistant, askBar, quiz, explainSimply, lectureMode, studySessions

    public var id: String { rawValue }

    /// Tools that need the on-device assistant to do anything.
    public var needsAssistant: Bool { self == .quiz || self == .explainSimply || self == .askBar }

    /// Off until the user turns it on: the assistant uses Apple Intelligence, which people should choose, and asking in
    /// the bar (with its glow) changes the bar everyone sees, so it's chosen too.
    public var isOptIn: Bool { self == .assistant || self == .askBar }

    public var displayName: String {
        switch self {
        case .reader: "Reader"
        case .darkMode: "Dark mode for websites"
        case .translate: "Translate pages"
        case .screenshots: "Screenshots"
        case .media: "Audio and picture in picture"
        case .passwords: "Passwords"
        case .bangs: "Bangs"
        case .boosts: "Boosts"
        case .focus: "Focus mode"
        case .webApps: "Web apps"
        case .notes: "Notes and clipboard"
        case .pageWatch: "Page watch"
        case .miniPlayer: "Spotify mini player"
        case .sideApps: "Side apps"
        case .vpn: "Proton VPN"
        case .mods: "Mods"
        case .assistant: "Assistant"
        case .askBar: "Ask in the bar"
        case .quiz: "Quiz me"
        case .explainSimply: "Explain simply"
        case .lectureMode: "Lecture mode"
        case .studySessions: "Study sessions"
        }
    }

    /// One line on what it does, for Settings and setup.
    public var summary: String {
        switch self {
        case .reader: "Read articles without ads or clutter, in the font and size you like."
        case .darkMode: "Turn bright websites dark, on every site or when your Mac is in dark mode."
        case .translate: "Translate a page into your language, right on your Mac."
        case .screenshots: "Capture part of a page, what's on screen or the whole page, then mark it up."
        case .media: "See which tabs play sound, mute them or set each one's volume, and pop videos out to picture in picture."
        case .passwords: "Save and fill passwords and verification codes, locked with Touch ID."
        case .bangs: "Type !yt, !w or !gh before a search to search that site directly."
        case .boosts: "Restyle a website for yourself: hide parts of it, change its font, colors and width."
        case .focus: "Hide everything but the page, block distracting sites for a while, and set daily site limits."
        case .webApps: "Turn a site into its own app, with its own window and Dock icon."
        case .notes: "Keep notes for each site and a scratchpad, and find things you copied."
        case .pageWatch: "Pick a price or label on a page, and get a notification when it changes."
        case .miniPlayer: "See what Spotify is playing, in a tab or the app, and play, skip or scrub from the sidebar."
        case .sideApps: "Keep chat, mail and music one click away in a slim bar, and open them beside the page."
        case .vpn: "Turn Proton VPN on or off from \(Brand.name) and see when it's on. Uses the Proton VPN app."
        case .mods: "Built-in page styles, filters, sounds while you click and type, and calm background sound."
        case .assistant: "Summarize pages, ask about them, tidy tabs and name downloads. On your Mac, unless you pick Claude or ChatGPT for the chat."
        case .askBar: "Ask the assistant in the search bar and get the answer right there, with a glow while it waits."
        case .quiz: "Turn a page into flashcards or a short quiz, and review saved cards when they're due."
        case .explainSimply: "Select hard text and get it in plain words, with the tricky terms explained."
        case .lectureMode: "Take notes stamped with a video's time, keep each site's speed, and read the transcript."
        case .studySessions: "Work and break timers that block distractions while you study, with a weekly summary."
        }
    }

    public var systemImage: String {
        switch self {
        case .reader: "text.page"
        case .darkMode: "circle.lefthalf.filled"
        case .translate: "translate"
        case .screenshots: "camera.viewfinder"
        case .media: "speaker.wave.2"
        case .passwords: "key"
        case .bangs: "exclamationmark.magnifyingglass"
        case .boosts: "paintbrush"
        case .focus: "moon.circle"
        case .webApps: "app.badge"
        case .notes: "note.text"
        case .pageWatch: "eye"
        case .miniPlayer: "music.note"
        case .sideApps: "sidebar.right"
        case .vpn: "network.badge.shield.half.filled"
        case .mods: "paintpalette"
        case .assistant: "sparkles"
        case .askBar: "sparkle.magnifyingglass"
        case .quiz: "rectangle.on.rectangle.angled"
        case .explainSimply: "text.bubble"
        case .lectureMode: "play.rectangle"
        case .studySessions: "timer"
        }
    }
}

/// When websites are made dark (with the Dark Reader engine).
public enum DarkPagesMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case off, always, withSystem

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .off: "Off"
        case .always: "On"
        case .withSystem: "When my Mac is in dark mode"
        }
    }
}

/// Decides whether a page should be made dark.
public enum DarkPagesPolicy {
    /// `host` is the page's host; sites in `offSites` (without "www.") cover their subdomains.
    public static func isDark(host: String?, mode: DarkPagesMode, offSites: Set<String>, systemIsDark: Bool) -> Bool {
        switch mode {
        case .off: return false
        case .withSystem where !systemIsDark: return false
        default: break
        }
        guard let host = host?.lowercased(), !host.isEmpty else { return false }
        return !offSites.contains { site in host == site || host.hasSuffix("." + site) }
    }

    /// The "Dark mode for websites" tool: makes the page in front dark if it's bright, else bright again (just this
    /// site). With no page in front it switches dark mode for every site.
    public static func toggled(host: String?, mode: DarkPagesMode, offSites: Set<String>,
                               systemIsDark: Bool) -> (mode: DarkPagesMode, offSites: Set<String>) {
        let applies = mode == .always || (mode == .withSystem && systemIsDark)
        guard let host = host.map(site(for:)), !host.isEmpty else { return (applies ? .off : .always, offSites) }
        if isDark(host: host, mode: mode, offSites: offSites, systemIsDark: systemIsDark) {
            return (mode, offSites.union([host]))
        }
        return (applies ? mode : .always, offSites.filter { host != $0 && !host.hasSuffix("." + $0) })
    }

    /// "www.example.com" → "example.com", the form `darkPagesOffSites` stores.
    public static func site(for host: String) -> String {
        let host = host.lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// How Reader shows articles.
public struct ReaderStyle: Codable, Equatable, Sendable {
    public enum Font: String, Codable, CaseIterable, Sendable, Identifiable {
        case serif, sansSerif
        public var id: String { rawValue }
        public var displayName: String { self == .serif ? "Serif" : "Sans serif" }
    }

    public enum Theme: String, Codable, CaseIterable, Sendable, Identifiable {
        case automatic, light, sepia, dark
        public var id: String { rawValue }
        public var displayName: String {
            switch self {
            case .automatic: "Automatic"
            case .light: "Light"
            case .sepia: "Sepia"
            case .dark: "Dark"
            }
        }
    }

    public static let textSizes: [Int] = [14, 16, 18, 20, 22, 25, 28, 32]

    public var font: Font = .serif
    public var theme: Theme = .automatic
    /// Points; one of `textSizes`.
    public var textSize = 20

    public init() {}

    /// The next size up or down, staying within `textSizes`.
    public func resized(by step: Int) -> ReaderStyle {
        var copy = self
        let index = Self.textSizes.firstIndex(of: textSize) ?? (Self.textSizes.firstIndex { $0 >= textSize } ?? 3)
        copy.textSize = Self.textSizes[min(max(index + step, 0), Self.textSizes.count - 1)]
        return copy
    }
}
