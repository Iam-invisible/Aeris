import Foundation

/// The Spotify themes Wisp ships: four styled themes that change more than colors (Turntable, Retrowave, Terminal,
/// Floating; their CSS is `SpotifyThemeStyles`), Spicetify color schemes in well-known open palettes, and two in
/// Wisp's own ink.
///
/// Why built in: most people want a palette, not a folder from GitHub; these are a few lines each and cost nothing
/// until one is on. Anyone with a Spicetify theme they love can import it (`SpicetifyTheme`).
public extension ModCatalog {
    /// The id of the theme someone imported (there's one at a time; importing another replaces it).
    /// Installed Spicetify snippets are page styles with ids that start with this.
    public static let spotifySnippetPrefix = "spotify.snippet."
    static let importedSpotifyThemeID = "spotify.imported"

    /// The site Spotify themes are for.
    static let spotifyWebPlayer = "open.spotify.com"

    static let spotifyThemes: [Mod] = [
        theme("turntable", "Turntable", "Warm walnut and amber. The song playing spins as a record in the player bar, and album covers sit in a sleeve with the record peeking out.", "opticaldisc", [
            "text": "f3e9dc", "subtext": "b8a99a", "main": "1f1a17", "main-elevated": "2a2420", "highlight": "302823",
            "highlight-elevated": "3a312b", "sidebar": "15110f", "player": "191412", "card": "27211d", "shadow": "0d0a09",
            "selected-row": "f3e9dc", "button": "e0a458", "button-active": "e0a458", "button-disabled": "5a4d43",
            "tab-active": "3a312b", "notification": "c97b4a", "notification-error": "e0675a", "misc": "7a6a5e",
        ], css: SpotifyThemeStyles.turntable),
        theme("retrowave", "Retrowave", "An 80s night drive: a neon grid under a pink sunset, chrome headings and glowing buttons.", "sun.horizon.fill", [
            "text": "fdf1ff", "subtext": "c3a6d8", "main": "1a0b2e", "main-elevated": "261245", "highlight": "2f1752",
            "highlight-elevated": "3a1d63", "sidebar": "0f0620", "player": "120726", "card": "241141", "shadow": "07020f",
            "selected-row": "ff71ce", "button": "ff2bd6", "button-active": "01cdfe", "button-disabled": "4e3a6b",
            "tab-active": "3a1d63", "notification": "01cdfe", "notification-error": "ff5c8a", "misc": "7b5ea7",
        ], css: SpotifyThemeStyles.retrowave),
        theme("terminal", "Terminal", "Spotify as a terminal app: monospace type, square boxes, covers in phosphor green and a blinking cursor.", "apple.terminal", [
            "text": "d0d0d0", "subtext": "8a8a8a", "main": "0c0c0c", "main-elevated": "141414", "highlight": "1a1a1a",
            "highlight-elevated": "222222", "sidebar": "000000", "player": "0c0c0c", "card": "111111", "shadow": "000000",
            "selected-row": "5af78e", "button": "5af78e", "button-active": "5af78e", "button-disabled": "3a3a3a",
            "tab-active": "1f3a26", "notification": "57c7ff", "notification-error": "ff5c57", "misc": "3c3c3c",
        ], css: SpotifyThemeStyles.terminal),
        theme("floating", "Floating", "Soft, rounded panels that float apart, a pill-shaped player and covers that lift when you point at them.", "square.stack.3d.up", [
            "text": "f5f5f7", "subtext": "a1a1aa", "main": "18181b", "main-elevated": "222226", "highlight": "27272c",
            "highlight-elevated": "303036", "sidebar": "0b0b0d", "player": "0b0b0d", "card": "1f1f23", "shadow": "000000",
            "selected-row": "f5f5f7", "button": "8b9cff", "button-active": "8b9cff", "button-disabled": "3f3f46",
            "tab-active": "303036", "notification": "8b9cff", "notification-error": "f87171", "misc": "52525b",
        ], css: SpotifyThemeStyles.floating),
        theme("ink", "Ink", "No green: Spotify in black, white and grays, like the rest of \(Brand.name).", "scribble", [
            "text": "f2f2f0", "subtext": "a3a3a0", "main": "151515", "main-elevated": "1f1f1f", "highlight": "242424",
            "highlight-elevated": "2e2e2e", "sidebar": "0b0b0b", "player": "0b0b0b", "card": "1c1c1c", "shadow": "000000",
            "selected-row": "f2f2f0", "button": "f2f2f0", "button-active": "f2f2f0", "button-disabled": "555555",
            "tab-active": "2e2e2e", "notification": "f2f2f0", "notification-error": "ff6b6b", "misc": "6a6a6a",
        ]),
        theme("paper", "Paper", "A light Spotify on warm paper with ink-black buttons.", "doc.plaintext", [
            "text": "1d1d1b", "subtext": "6b6a66", "main": "f6f4ef", "main-elevated": "eeebe4", "highlight": "e7e3da",
            "highlight-elevated": "ddd8cd", "sidebar": "e6e2d9", "player": "e6e2d9", "card": "efece5", "shadow": "c9c4b8",
            "selected-row": "1d1d1b", "button": "1d1d1b", "button-active": "1d1d1b", "button-disabled": "b5b1a8",
            "tab-active": "ddd8cd", "notification": "1d1d1b", "notification-error": "c0392b", "misc": "9b978e",
        ]),
        theme("nord", "Nord", "Arctic blue-grays with frosty cyan buttons.", "snowflake", [
            "text": "eceff4", "subtext": "b8c0cf", "main": "2e3440", "main-elevated": "3b4252", "highlight": "3b4252",
            "highlight-elevated": "434c5e", "sidebar": "272c36", "player": "272c36", "card": "3b4252", "shadow": "1f232b",
            "selected-row": "d8dee9", "button": "88c0d0", "button-active": "8fbcbb", "button-disabled": "4c566a",
            "tab-active": "434c5e", "notification": "5e81ac", "notification-error": "bf616a", "misc": "4c566a",
        ]),
        theme("catppuccinMocha", "Catppuccin Mocha", "Soft pastels on a deep purple-gray, with mauve buttons.", "cup.and.saucer", [
            "text": "cdd6f4", "subtext": "a6adc8", "main": "1e1e2e", "main-elevated": "313244", "highlight": "313244",
            "highlight-elevated": "45475a", "sidebar": "11111b", "player": "181825", "card": "313244", "shadow": "11111b",
            "selected-row": "bac2de", "button": "cba6f7", "button-active": "cba6f7", "button-disabled": "585b70",
            "tab-active": "45475a", "notification": "89b4fa", "notification-error": "f38ba8", "misc": "6c7086",
        ]),
        theme("catppuccinLatte", "Catppuccin Latte", "Catppuccin's light flavor: milky grays and purple buttons.", "mug", [
            "text": "4c4f69", "subtext": "6c6f85", "main": "eff1f5", "main-elevated": "e6e9ef", "highlight": "dce0e8",
            "highlight-elevated": "ccd0da", "sidebar": "dce0e8", "player": "e6e9ef", "card": "e6e9ef", "shadow": "bcc0cc",
            "selected-row": "5c5f77", "button": "8839ef", "button-active": "8839ef", "button-disabled": "9ca0b0",
            "tab-active": "ccd0da", "notification": "1e66f5", "notification-error": "d20f39", "misc": "8c8fa1",
        ]),
        theme("dracula", "Dracula", "Dark purple-gray with pink and green, the classic code editor theme.", "theatermasks", [
            "text": "f8f8f2", "subtext": "b6b8cc", "main": "282a36", "main-elevated": "343746", "highlight": "44475a",
            "highlight-elevated": "4d5066", "sidebar": "1e1f29", "player": "21222c", "card": "343746", "shadow": "191a21",
            "selected-row": "f8f8f2", "button": "ff79c6", "button-active": "50fa7b", "button-disabled": "6272a4",
            "tab-active": "44475a", "notification": "bd93f9", "notification-error": "ff5555", "misc": "6272a4",
        ]),
        theme("gruvbox", "Gruvbox", "Warm retro browns with yellow and green.", "sunset", [
            "text": "ebdbb2", "subtext": "a89984", "main": "282828", "main-elevated": "32302f", "highlight": "3c3836",
            "highlight-elevated": "504945", "sidebar": "1d2021", "player": "1d2021", "card": "32302f", "shadow": "141617",
            "selected-row": "d5c4a1", "button": "fabd2f", "button-active": "b8bb26", "button-disabled": "665c54",
            "tab-active": "504945", "notification": "83a598", "notification-error": "fb4934", "misc": "928374",
        ]),
        theme("rosePine", "Rosé Pine", "Dusky violet with rose and iris accents.", "camera.macro", [
            "text": "e0def4", "subtext": "908caa", "main": "191724", "main-elevated": "1f1d2e", "highlight": "26233a",
            "highlight-elevated": "312d4a", "sidebar": "13111d", "player": "1f1d2e", "card": "1f1d2e", "shadow": "0f0e17",
            "selected-row": "e0def4", "button": "ebbcba", "button-active": "c4a7e7", "button-disabled": "524f67",
            "tab-active": "26233a", "notification": "9ccfd8", "notification-error": "eb6f92", "misc": "6e6a86",
        ]),
        theme("tokyoNight", "Tokyo Night", "City-at-night navy with neon blue and green.", "building.2", [
            "text": "c0caf5", "subtext": "9aa5ce", "main": "1a1b26", "main-elevated": "24283b", "highlight": "292e42",
            "highlight-elevated": "343a55", "sidebar": "16161e", "player": "16161e", "card": "24283b", "shadow": "101014",
            "selected-row": "a9b1d6", "button": "7aa2f7", "button-active": "9ece6a", "button-disabled": "565f89",
            "tab-active": "292e42", "notification": "7dcfff", "notification-error": "f7768e", "misc": "565f89",
        ]),
    ]

    private static func theme(_ id: String, _ title: String, _ summary: String, _ symbol: String,
                              _ colors: [String: String], css: String = "") -> Mod {
        Mod(id: "spotify.\(id)", title: title, summary: summary, symbol: symbol,
            effect: .spotifyTheme(SpicetifyColorScheme(name: title, colors: colors), userCSS: css))
    }
}
