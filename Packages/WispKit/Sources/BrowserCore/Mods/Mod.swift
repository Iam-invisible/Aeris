import Foundation

/// One built-in mod: a small change to how Wisp sounds or how pages look, picked from the Mods menu.
///
/// Why built in: Opera GX's mods are a big part of its charm, but a mod store means downloads, reviews and code from
/// strangers. Wisp ships a short list instead: page styles and filters are plain CSS (the worst a stale one can do is
/// nothing), and sounds are made on the Mac from a few lines of math, so the download doesn't grow and nothing plays
/// or loads until a mod is picked.
public struct Mod: Identifiable, Equatable, Sendable {
    /// What a mod does.
    public enum Effect: Equatable, Sendable {
        /// CSS for some sites (empty `sites` means every site). Sites are stored without "www." and cover subdomains.
        case style(sites: [String], css: String)
        /// CSS for every page that changes how the whole page looks (one filter at a time).
        case filter(css: String)
        /// Short sounds when tabs open and close and Spaces change.
        case browserSounds(ModVoice)
        /// A sound for each key you type.
        case keyboardSounds(ModVoice)
        /// A calm loop that plays while Wisp is in front.
        case ambience(ModAmbience)
        /// One of Wisp's own features, listed in the store's Tools (see `ModToolGroup`).
        case tool(BrowserFeature)
        /// A Spicetify color scheme (and an imported theme's `user.css`) on Spotify's web player.
        case spotifyTheme(SpicetifyColorScheme, userCSS: String)
    }

    public let id: String
    public let title: String
    public let summary: String
    /// An SF Symbol for its tile in the Mods store.
    public let symbol: String
    public let effect: Effect

    public init(id: String, title: String, summary: String, symbol: String, effect: Effect) {
        self.id = id
        self.title = title
        self.summary = summary
        self.symbol = symbol
        self.effect = effect
    }

    public var kind: ModKind {
        switch effect {
        case .style: .pageStyle
        case .filter: .filter
        case .browserSounds: .browserSounds
        case .keyboardSounds: .keyboardSounds
        case .ambience: .ambience
        case .tool: .tool
        case .spotifyTheme: .spotifyTheme
        }
    }

    /// The CSS this mod adds to pages, if it's a page style or a filter.
    public var css: String? {
        switch effect {
        case .style(_, let css), .filter(let css): css
        case .spotifyTheme(let scheme, let userCSS): userCSS.isEmpty ? scheme.css : scheme.css + "\n" + userCSS
        default: nil
        }
    }

    /// Where it works, for the store's detail card: "Every site", "youtube.com" or "Wisp".
    public var worksOn: String {
        switch effect {
        case .style(let sites, _) where !sites.isEmpty: sites.joined(separator: ", ")
        case .style, .filter: "Every site"
        case .spotifyTheme: ModCatalog.spotifyWebPlayer
        case .browserSounds, .keyboardSounds, .ambience, .tool: Brand.name
        }
    }

    /// What installing it takes, honestly: the CSS's size, or that sounds are made on the Mac.
    public var sizeDescription: String {
        if kind == .tool { return "Built in" }
        guard let css else { return "Made on your Mac" }
        let bytes = css.utf8.count
        return bytes < 1000 ? "\(bytes) bytes of CSS" : String(format: "%.1f KB of CSS", Double(bytes) / 1000)
    }

    /// The sites a page style or Spotify theme is for; empty for every site (and for mods that aren't for pages).
    public var sites: [String] {
        switch effect {
        case .style(let sites, _): sites
        case .spotifyTheme: [ModCatalog.spotifyWebPlayer]
        default: []
        }
    }
}

/// The store's kinds and the Mods menu's sections. Filters and the three kinds of sound are one-at-a-time; page
/// styles can be mixed. Tools are Wisp's own features (`ModToolGroup`), kept out of the Mods menu.
public enum ModKind: String, CaseIterable, Sendable, Identifiable {
    case pageStyle, filter, spotifyTheme, browserSounds, keyboardSounds, ambience, tool

    /// The kinds under "Looks & sounds": everything but tools.
    public static let looks: [ModKind] = allCases.filter { $0 != .tool }

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pageStyle: "Page styles"
        case .filter: "Filters"
        case .spotifyTheme: "Spotify themes"
        case .browserSounds: "Browser sounds"
        case .keyboardSounds: "Keyboard sounds"
        case .ambience: "Ambience"
        case .tool: "Tools"
        }
    }

    /// Whether this kind puts CSS on pages (and so goes in the mods' page script).
    public var isForPages: Bool { self == .pageStyle || self == .filter || self == .spotifyTheme }

    /// Whether turning one on turns the others of this kind off.
    public var isOneAtATime: Bool { self != .pageStyle && self != .tool }

    public var systemImage: String {
        switch self {
        case .pageStyle: "paintbrush"
        case .filter: "camera.filters"
        case .spotifyTheme: "music.note.list"
        case .browserSounds: "speaker.wave.2"
        case .keyboardSounds: "keyboard"
        case .ambience: "cloud.rain"
        case .tool: "square.grid.2x2"
        }
    }
}

/// How a sound mod sounds. Any voice can play any `ModSoundEvent`.
public enum ModVoice: String, CaseIterable, Sendable {
    /// Rounded sine blips; a low thock for keys.
    case soft
    /// 8-bit square waves.
    case retro
    /// Bright bell-like tones with a long ring.
    case glass
    /// A sharp click for keys and a small bell for Return.
    case typewriter
    /// Little pops that change pitch.
    case bubbles
    /// Marimba: wooden bars with a short ring.
    case wood
    /// Plucked strings (Karplus–Strong).
    case pluck
    /// Laser sweeps with a warble.
    case scifi
    /// Clicky key switches: a click down and a click up.
    case mechanical
}

/// What a sound mod reacts to.
public enum ModSoundEvent: String, CaseIterable, Sendable {
    case tabOpen, tabClose, spaceSwitch, key, keyReturn, keyDelete
}

/// The background loops.
public enum ModAmbience: String, CaseIterable, Sendable {
    case rain, brownNoise, waves, fireplace, wind, crickets, stream
}
