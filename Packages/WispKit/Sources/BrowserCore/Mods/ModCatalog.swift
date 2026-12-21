import Foundation

/// Every mod Wisp ships, in the order the Mods menu lists them.
///
/// Why a fixed list: see `Mod`. Page styles only touch what they name and use `!important` sparingly, so a site
/// redesign leaves the page as it was rather than broken. Filters go on the root element, which (unlike any other
/// element) doesn't change where fixed headers sit.
public enum ModCatalog {
    /// Everything in the store: looks and sounds, then tools.
    public static let all: [Mod] = looks + tools

    /// Page styles, filters, Spotify themes and sounds: the mods that live in the Mods menu.
    public static let looks: [Mod] = pageStyles + filters + spotifyThemes + browserSounds + keyboardSounds + ambience

    /// A look or sound by id (never a tool: those are features, not entries in `ModSettings`).
    public static func look(id: String) -> Mod? { looks.first { $0.id == id } }

    public static func mod(id: String) -> Mod? { all.first { $0.id == id } }

    public static func mods(of kind: ModKind) -> [Mod] { all.filter { $0.kind == kind } }

    /// The mod the store shows big at the top: a different one each day, the same all day.
    public static func featured(on date: Date = .now, calendar: Calendar = .current) -> Mod {
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return all[day % all.count]
    }

    /// Mods whose title, summary, kind or site contains every word of `query` (case and accents ignored).
    public static func search(_ query: String) -> [Mod] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return all }
        return all.filter { mod in
            let text = [mod.title, mod.summary, mod.kind.displayName, mod.worksOn, mod.toolGroup?.displayName ?? ""]
                .joined(separator: " ")
            return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    // MARK: Page styles

    static let pageStyles: [Mod] = [
        Mod(id: "style.highlighter", title: "Highlighter selection",
            summary: "Selected text looks marked with a yellow highlighter, on every site.",
            symbol: "highlighter", effect: .style(sites: [], css: """
            ::selection { background-color: rgba(255, 212, 0, 0.5) !important; color: inherit !important; }
            """)),
        Mod(id: "style.still", title: "Still pages",
            summary: "Stops page animations and moving parts, on every site.",
            symbol: "pause.circle", effect: .style(sites: [], css: """
            *, *::before, *::after {
              animation-duration: 0.001ms !important; animation-iteration-count: 1 !important;
              transition-duration: 0.001ms !important; scroll-behavior: auto !important;
            }
            """)),
        Mod(id: "style.focusRings", title: "Clear focus rings",
            summary: "A bold outline around whatever the keyboard is on, on every site.",
            symbol: "square.dashed", effect: .style(sites: [], css: """
            :focus-visible { outline: 2px solid currentColor !important; outline-offset: 2px !important; }
            """)),
        Mod(id: "style.youtubeCalmThumbnails", title: "YouTube: calm thumbnails",
            summary: "Thumbnails stay gray until you point at them.",
            symbol: "photo.on.rectangle", effect: .style(sites: ["youtube.com"], css: """
            ytd-thumbnail img, yt-thumbnail-view-model img, .ytThumbnailViewModelImage img,
            ytd-playlist-thumbnail img { filter: grayscale(1) contrast(0.95); transition: filter 0.2s; }
            ytd-thumbnail:hover img, yt-thumbnail-view-model:hover img, .ytThumbnailViewModelImage:hover img,
            ytd-playlist-thumbnail:hover img { filter: none; }
            """)),
        Mod(id: "style.wikipediaBook", title: "Wikipedia: book pages",
            summary: "Articles in a book serif, with roomier lines and a comfortable width.",
            symbol: "book", effect: .style(sites: ["wikipedia.org"], css: """
            .mw-parser-output { font-family: "Iowan Old Style", Charter, Georgia, serif !important; }
            .mw-parser-output p, .mw-parser-output li { font-size: 1.06rem; line-height: 1.7 !important; }
            .mw-parser-output > p { max-width: 42em; }
            """)),
        Mod(id: "style.hackerNewsComfort", title: "Hacker News: comfortable",
            summary: "Bigger text and roomier comments, in a narrower column.",
            symbol: "text.alignleft", effect: .style(sites: ["news.ycombinator.com"], css: """
            #hnmain { width: min(100%, 960px) !important; }
            .titleline, .commtext { font-size: 15px !important; line-height: 1.55 !important; }
            .subtext, .comhead { font-size: 12px !important; }
            """)),
        Mod(id: "style.underlineLinks", title: "Underlined links",
            summary: "Links in text are always underlined, so you can spot them without color.",
            symbol: "underline", effect: .style(sites: [], css: """
            p a, li a, td a, dd a, blockquote a {
              text-decoration: underline !important; text-underline-offset: 0.18em !important;
              text-decoration-thickness: 0.08em !important;
            }
            """)),
        Mod(id: "style.easyReading", title: "Easy reading spacing",
            summary: "A little more room between letters, words and lines, which helps many people with dyslexia.",
            symbol: "textformat", effect: .style(sites: [], css: """
            p, li, dd, blockquote {
              letter-spacing: 0.03em !important; word-spacing: 0.14em !important; line-height: 1.7 !important;
            }
            """)),
        Mod(id: "style.codeFont", title: "Code in SF Mono",
            summary: "Code on every site in Apple's own monospaced font.",
            symbol: "chevron.left.forwardslash.chevron.right", effect: .style(sites: [], css: """
            pre, code, kbd, samp, tt { font-family: ui-monospace, "SF Mono", Menlo, monospace !important; }
            pre, pre code { line-height: 1.5 !important; }
            """)),
        Mod(id: "style.githubWide", title: "GitHub: full width",
            summary: "Repositories, pull requests and code use the whole window.",
            symbol: "arrow.left.and.right.square", effect: .style(sites: ["github.com"], css: """
            .container-xl, .container-lg, .container-md { max-width: none !important; }
            """)),
        Mod(id: "style.youtubeNoComments", title: "YouTube: no comments",
            summary: "Hides the comments under videos. Live chat stays.",
            symbol: "bubble.left.and.bubble.right", effect: .style(sites: ["youtube.com"], css: """
            ytd-comments#comments, ytd-item-section-renderer#sections[section-identifier="comment-item-section"] {
              display: none !important;
            }
            """)),
        Mod(id: "style.youtubeNoEndCards", title: "YouTube: no end cards",
            summary: "No video tiles popping up over the last seconds of a video.",
            symbol: "film", effect: .style(sites: ["youtube.com"], css: """
            .ytp-ce-element, .ytp-endscreen-content, .ytp-ce-covering-overlay { display: none !important; }
            """)),
        Mod(id: "style.xNoCounts", title: "X: no counts",
            summary: "Hides like, repost and view counts on posts, so you read the post, not the numbers.",
            symbol: "number", effect: .style(sites: ["x.com", "twitter.com"], css: """
            [data-testid="app-text-transition-container"] { visibility: hidden !important; }
            """)),
    ]

    // MARK: Filters

    static let filters: [Mod] = [
        Mod(id: "filter.warm", title: "Warm evening",
            summary: "Pages turn a little warmer and softer, easier on tired eyes.",
            symbol: "sun.horizon", effect: .filter(css: "html { filter: sepia(0.2) saturate(0.9) brightness(0.97) !important; }")),
        Mod(id: "filter.dim", title: "Dim",
            summary: "Every page a shade darker, for late nights.",
            symbol: "moon", effect: .filter(css: "html { filter: brightness(0.82) contrast(0.96) !important; }")),
        Mod(id: "filter.grayscale", title: "Grayscale",
            summary: "Takes the color out of every page, so feeds feel less grabby.",
            symbol: "drop.halffull", effect: .filter(css: "html { filter: grayscale(1) !important; }")),
        Mod(id: "filter.retro", title: "Retro screen",
            summary: "Faint scan lines and a dark edge, like an old monitor.",
            symbol: "tv", effect: .filter(css: """
            html { filter: contrast(1.06) saturate(1.1) !important; }
            html::after {
              content: ""; position: fixed; inset: 0; pointer-events: none; z-index: 2147483647;
              background: repeating-linear-gradient(to bottom, rgba(0, 0, 0, 0.08) 0 1px, transparent 1px 3px);
              box-shadow: inset 0 0 140px rgba(0, 0, 0, 0.35);
            }
            """)),
        Mod(id: "filter.neon", title: "Neon",
            summary: "Shifted, punchier colors for a gaming look.",
            symbol: "rays", effect: .filter(css: "html { filter: hue-rotate(-25deg) saturate(1.4) contrast(1.05) !important; }")),
        Mod(id: "filter.sepia", title: "Sepia",
            summary: "Every page in old-photo browns.",
            symbol: "camera", effect: .filter(css: "html { filter: sepia(0.75) contrast(0.95) !important; }")),
        Mod(id: "filter.highContrast", title: "High contrast",
            summary: "Darker text and stronger edges, for pale, low-contrast sites.",
            symbol: "circle.righthalf.filled", effect: .filter(css: "html { filter: contrast(1.3) saturate(1.1) !important; }")),
        Mod(id: "filter.quickDark", title: "Quick dark",
            summary: "Flips bright pages dark, and flips photos and videos back so they look right.",
            symbol: "moon.stars", effect: .filter(css: """
            html { filter: invert(0.92) hue-rotate(180deg) !important; background: #fff; }
            img, video, picture, canvas, iframe, svg image, [style*="background-image"] {
              filter: invert(1) hue-rotate(180deg) !important;
            }
            """)),
        Mod(id: "filter.moonlight", title: "Moonlight",
            summary: "A cool, blue-gray wash, like reading by the moon.",
            symbol: "moon.zzz",
            effect: .filter(css: "html { filter: sepia(0.3) hue-rotate(175deg) saturate(0.8) brightness(0.92) !important; }")),
        Mod(id: "filter.terminal", title: "Terminal green",
            summary: "Everything in shades of green, like an old computer terminal.",
            symbol: "terminal",
            effect: .filter(css: "html { filter: grayscale(1) sepia(1) hue-rotate(65deg) saturate(2.5) brightness(0.9) !important; }")),
        Mod(id: "filter.pastel", title: "Pastel",
            summary: "Softer, lighter colors on every page.",
            symbol: "paintbrush.pointed",
            effect: .filter(css: "html { filter: saturate(0.6) contrast(0.88) brightness(1.04) !important; }")),
    ]

    // MARK: Sounds

    static let browserSounds: [Mod] = [
        Mod(id: "sounds.soft", title: "Soft",
            summary: "Gentle blips when tabs open and close and when you change Spaces.",
            symbol: "speaker.wave.1", effect: .browserSounds(.soft)),
        Mod(id: "sounds.retro", title: "Retro",
            summary: "8-bit beeps, like an old console.",
            symbol: "gamecontroller", effect: .browserSounds(.retro)),
        Mod(id: "sounds.glass", title: "Glass",
            summary: "Bright chimes that ring out.",
            symbol: "bell", effect: .browserSounds(.glass)),
        Mod(id: "sounds.wood", title: "Wood",
            summary: "Warm marimba notes, like tapping wooden bars.",
            symbol: "tree", effect: .browserSounds(.wood)),
        Mod(id: "sounds.pluck", title: "Pluck",
            summary: "Plucked guitar strings; changing Spaces strums a chord.",
            symbol: "guitars", effect: .browserSounds(.pluck)),
        Mod(id: "sounds.scifi", title: "Sci-fi",
            summary: "Laser pews and warbles from a spaceship console.",
            symbol: "antenna.radiowaves.left.and.right", effect: .browserSounds(.scifi)),
    ]

    static let keyboardSounds: [Mod] = [
        Mod(id: "keys.soft", title: "Soft keys",
            summary: "A low, muted thock for every key, like a quiet mechanical keyboard.",
            symbol: "keyboard", effect: .keyboardSounds(.soft)),
        Mod(id: "keys.typewriter", title: "Typewriter",
            summary: "Sharp clicks, with a bell when you press Return.",
            symbol: "text.cursor", effect: .keyboardSounds(.typewriter)),
        Mod(id: "keys.bubbles", title: "Bubbles",
            summary: "Little pops that change pitch as you type.",
            symbol: "bubbles.and.sparkles", effect: .keyboardSounds(.bubbles)),
        Mod(id: "keys.mechanical", title: "Mechanical",
            summary: "A crisp click down and a softer one up, like clicky switches.",
            symbol: "command", effect: .keyboardSounds(.mechanical)),
        Mod(id: "keys.wood", title: "Wood blocks",
            summary: "A soft wooden knock for every key, a lower one for Return.",
            symbol: "hammer", effect: .keyboardSounds(.wood)),
        Mod(id: "keys.pluck", title: "Pluck",
            summary: "Each key plucks a string, wandering up and down a scale.",
            symbol: "music.quarternote.3", effect: .keyboardSounds(.pluck)),
    ]

    static let ambience: [Mod] = [
        Mod(id: "ambience.rain", title: "Rain",
            summary: "Steady rain with the odd drop. Plays while \(Brand.name) is in front.",
            symbol: "cloud.rain", effect: .ambience(.rain)),
        Mod(id: "ambience.brownNoise", title: "Brown noise",
            summary: "A deep, even rumble that masks chatter. Plays while \(Brand.name) is in front.",
            symbol: "waveform", effect: .ambience(.brownNoise)),
        Mod(id: "ambience.waves", title: "Waves",
            summary: "Slow swells, like the sea. Plays while \(Brand.name) is in front.",
            symbol: "water.waves", effect: .ambience(.waves)),
        Mod(id: "ambience.fireplace", title: "Fireplace",
            summary: "A low fire that crackles and pops. Plays while \(Brand.name) is in front.",
            symbol: "flame", effect: .ambience(.fireplace)),
        Mod(id: "ambience.wind", title: "Wind",
            summary: "Wind rising and falling outside. Plays while \(Brand.name) is in front.",
            symbol: "wind", effect: .ambience(.wind)),
        Mod(id: "ambience.crickets", title: "Crickets",
            summary: "A summer night with crickets chirping. Plays while \(Brand.name) is in front.",
            symbol: "leaf", effect: .ambience(.crickets)),
        Mod(id: "ambience.stream", title: "Stream",
            summary: "Water running over stones. Plays while \(Brand.name) is in front.",
            symbol: "drop", effect: .ambience(.stream)),
    ]
}
