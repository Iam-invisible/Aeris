import Foundation

/// A hand-picked set of mods with a theme, shown as a banner in the Mods store's Discover page, like an app store's
/// editorial collections.
///
/// Why: twenty mods in five kinds is a list; "Calm the web" or "Sounds like a game" tells you why you'd want a few of
/// them together, and mixes kinds the kind shelves keep apart.
public struct ModCollection: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let modIDs: [String]

    public var mods: [Mod] { modIDs.compactMap(ModCatalog.mod(id:)) }

    public static let all: [ModCollection] = [
        ModCollection(id: "calm", title: "Calm the web", subtitle: "Less color, less motion, fewer things grabbing at you.",
                      modIDs: ["style.still", "filter.grayscale", "style.youtubeCalmThumbnails", "filter.dim"]),
        ModCollection(id: "game", title: "Sounds like a game", subtitle: "Beeps, pops and a screen with scan lines.",
                      modIDs: ["sounds.retro", "keys.bubbles", "filter.retro", "filter.neon"]),
        ModCollection(id: "reading", title: "Made for reading", subtitle: "Book type, roomy lines and a warm page.",
                      modIDs: ["style.wikipediaBook", "style.hackerNewsComfort", "style.highlighter", "filter.warm"]),
        ModCollection(id: "focus", title: "Focus soundtrack", subtitle: "Steady sound to work to, and soft keys.",
                      modIDs: ["ambience.brownNoise", "ambience.rain", "ambience.waves", "keys.soft"]),
        ModCollection(id: "cozy", title: "Cozy corner", subtitle: "A fire, warm wood and pages like old photos.",
                      modIDs: ["ambience.fireplace", "keys.wood", "sounds.wood", "filter.sepia"]),
        ModCollection(id: "night", title: "Night owl", subtitle: "Dark pages, a cool light and crickets outside.",
                      modIDs: ["filter.quickDark", "filter.moonlight", "ambience.crickets", "keys.soft"]),
        ModCollection(id: "feeds", title: "Quieter feeds", subtitle: "No comments, counts or end cards pulling you along.",
                      modIDs: ["style.youtubeNoComments", "style.youtubeNoEndCards", "style.xNoCounts", "style.youtubeCalmThumbnails"]),
        ModCollection(id: "access", title: "Easier to read", subtitle: "Clear links, roomier text and stronger contrast.",
                      modIDs: ["style.underlineLinks", "style.easyReading", "filter.highContrast", "style.focusRings"]),
    ]

    public static func collection(id: String) -> ModCollection? { all.first { $0.id == id } }
}

public extension ModKind {
    /// A line for the store's product page on how this kind of mod works.
    var storeBlurb: String {
        switch self {
        case .pageStyle:
            "Adds a small stylesheet to the pages it's for. Turn it off and they're back as they were, without a reload."
        case .filter:
            "Changes how every page looks, like a lens over the web. One filter at a time; turning one on turns the other off."
        case .spotifyTheme:
            "Recolors Spotify's web player with a Spicetify color scheme, in CSS only. One theme at a time. Got a Spicetify theme folder? Import its color.ini and user.css from the Spotify themes page."
        case .browserSounds:
            "Plays a short sound when a tab opens or closes and when you change Spaces. One set of browser sounds at a time."
        case .keyboardSounds:
            "Plays a sound for each key you type, in pages and in \(Brand.name). Shortcuts and held keys stay quiet."
        case .ambience:
            "A loop that plays while \(Brand.name) is in front and pauses when you switch to another app."
        case .tool:
            "Part of \(Brand.name), so there's nothing to download. Get switches it on with its menus and buttons; Uninstall switches it off and keeps what you saved in it."
        }
    }

    /// Singular, for "Page style" in the product page's info strip.
    var singularName: String {
        switch self {
        case .pageStyle: "Page style"
        case .filter: "Filter"
        case .spotifyTheme: "Spotify theme"
        case .browserSounds: "Browser sounds"
        case .keyboardSounds: "Keyboard sounds"
        case .ambience: "Ambience"
        case .tool: "Tool"
        }
    }
}
