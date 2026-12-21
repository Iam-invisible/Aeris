import Foundation

/// One Spicetify color scheme (a `[section]` of a theme's `color.ini`), and the CSS that puts it on Spotify's web
/// player.
///
/// Why Spicetify's format: Spicetify themes the Spotify desktop app, and thousands of color schemes already exist in
/// its `color.ini` format. The web player (open.spotify.com) is the same app without Spicetify's patching, but it
/// draws every surface from a short list of Encore theme variables (`--background-base`, `--text-subdued`, …) on
/// `.encore-dark-theme`. Pointing those at Spicetify's `--spice-*` colors recolors the whole player with plain CSS,
/// and also defines the `--spice-*` and `--spice-rgb-*` variables a theme's `user.css` expects.
///
/// The few surfaces Spotify paints with a fixed black (the frame between panels, the top bar, the player bar) are
/// reached through stable hooks: element ids and `data-testid`s, never Spotify's hashed class names. If Spotify
/// renames them, those surfaces stay black and everything else is still themed.
public struct SpicetifyColorScheme: Codable, Equatable, Sendable {
    public var name: String
    /// Key (as in `color.ini`, lowercased) → "rrggbb".
    public var colors: [String: String]

    public init(name: String, colors: [String: String]) {
        self.name = name
        var clean: [String: String] = [:]
        for (key, value) in colors {
            let key = key.lowercased()
            if Self.isValidKey(key), let rgb = SpicetifyRGB(value) { clean[key] = rgb.hex }
        }
        self.colors = clean
    }

    /// The keys Spicetify's own color schemes set, in its order.
    public static let keys = ["text", "subtext", "main", "main-elevated", "highlight", "highlight-elevated", "sidebar",
                              "player", "card", "shadow", "selected-row", "button", "button-active", "button-disabled",
                              "tab-active", "notification", "notification-error", "misc"]

    /// Spotify's own colors, for a key nothing in the scheme stands in for.
    static let spotifyDefaults: [String: String] = [
        "text": "ffffff", "subtext": "b3b3b3", "main": "121212", "main-elevated": "1f1f1f", "highlight": "1f1f1f",
        "highlight-elevated": "2a2a2a", "sidebar": "000000", "player": "000000", "card": "1f1f1f", "shadow": "000000",
        "selected-row": "ffffff", "button": "1ed760", "button-active": "1ed760", "button-disabled": "535353",
        "tab-active": "2a2a2a", "notification": "3d91f4", "notification-error": "e22134", "misc": "7f7f7f",
    ]

    /// A key a scheme leaves out borrows from a related key it does set, so an old or short scheme still looks
    /// like itself instead of getting Spotify's green and black in places.
    static let standIns: [String: [String]] = [
        "main-elevated": ["card", "main"], "highlight": ["main-elevated", "card"],
        "highlight-elevated": ["highlight", "main-elevated", "card"], "sidebar": ["main"], "player": ["sidebar", "main"],
        "card": ["main-elevated", "main"], "shadow": ["sidebar"], "selected-row": ["text"], "button": ["button-active"],
        "button-active": ["button"], "button-disabled": ["misc", "subtext"], "tab-active": ["highlight", "card"],
        "notification": ["button"], "misc": ["subtext"],
    ]

    /// The color for `key`: the scheme's own, a stand-in's, or Spotify's.
    public func color(_ key: String) -> SpicetifyRGB {
        if let own = colors[key].flatMap(SpicetifyRGB.init) { return own }
        for standIn in Self.standIns[key] ?? [] {
            if let color = colors[standIn].flatMap(SpicetifyRGB.init) { return color }
        }
        return SpicetifyRGB(Self.spotifyDefaults[key] ?? "000000")!
    }

    /// Whether the scheme is light (dark text on a light page), from its main color.
    public var isLight: Bool { color("main").luminance > 0.5 }

    /// Keys go into CSS variable names, so only letters, digits and dashes.
    static func isValidKey(_ key: String) -> Bool {
        !key.isEmpty && key.count <= 48 && key.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }
    }

    // MARK: color.ini

    /// Every scheme in a `color.ini`, in file order. Lines before the first `[section]` make a scheme named
    /// "Default"; comments (`;` or `#` at the start of a line, `;` after a value) and values that aren't colors are
    /// skipped, as Spicetify does. Schemes with no colors are dropped.
    public static func schemes(fromINI text: String) -> [SpicetifyColorScheme] {
        var schemes: [(name: String, colors: [String: String])] = []
        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") || (line.hasPrefix("#") && !line.contains("=")) { continue }
            if line.hasPrefix("["), let end = line.firstIndex(of: "]") {
                let name = line[line.index(after: line.startIndex)..<end].trimmingCharacters(in: .whitespaces)
                schemes.append((name.isEmpty ? "Default" : name, [:]))
                continue
            }
            if let comment = line.firstIndex(of: ";") { line = String(line[..<comment]) }
            guard let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            guard isValidKey(key), let rgb = SpicetifyRGB(value) else { continue }
            if schemes.isEmpty { schemes.append(("Default", [:])) }
            schemes[schemes.count - 1].colors[key] = rgb.hex
        }
        return schemes.filter { !$0.colors.isEmpty }.map { SpicetifyColorScheme(name: $0.name, colors: $0.colors) }
    }

    // MARK: CSS

    /// The stylesheet for open.spotify.com: the `--spice-*` variables, Spotify's theme variables pointed at them, and
    /// the fixed-black surfaces repainted.
    public var css: String {
        let accent = color("button-active")
        let onAccent = "#" + accent.readableText.hex
        var variables: [String] = []
        let extraKeys = colors.keys.filter { !Self.keys.contains($0) }.sorted()
        for key in Self.keys + extraKeys {
            let rgb = color(key)
            variables.append("--spice-\(key): #\(rgb.hex); --spice-rgb-\(key): \(rgb.r),\(rgb.g),\(rgb.b);")
        }
        let base: [(String, String)] = [
            ("--background-base", "var(--spice-main)"), ("--background-highlight", "var(--spice-highlight)"),
            ("--background-press", "var(--spice-shadow)"), ("--background-elevated-base", "var(--spice-main-elevated)"),
            ("--background-elevated-highlight", "var(--spice-highlight-elevated)"),
            ("--background-elevated-press", "var(--spice-main-elevated)"),
            ("--background-tinted-base", "rgba(var(--spice-rgb-selected-row), 0.1)"),
            ("--background-tinted-highlight", "rgba(var(--spice-rgb-selected-row), 0.14)"),
            ("--background-tinted-press", "rgba(var(--spice-rgb-selected-row), 0.21)"),
            ("--text-base", "var(--spice-text)"), ("--text-subdued", "var(--spice-subtext)"),
            ("--text-bright-accent", "var(--spice-button)"), ("--text-positive", "var(--spice-button)"),
            ("--text-negative", "var(--spice-notification-error)"), ("--text-announcement", "var(--spice-notification)"),
            ("--essential-base", "var(--spice-text)"), ("--essential-subdued", "var(--spice-button-disabled)"),
            ("--essential-bright-accent", "var(--spice-button-active)"), ("--essential-positive", "var(--spice-button)"),
            ("--essential-negative", "var(--spice-notification-error)"),
            ("--essential-announcement", "var(--spice-notification)"),
            ("--decorative-base", "var(--spice-text)"), ("--decorative-subdued", "var(--spice-card)"),
            ("--parents-essential-base", "var(--spice-text)"),
        ]
        let onButton: [(String, String)] = [
            ("--background-base", "var(--spice-button-active)"), ("--background-highlight", "var(--spice-button-active)"),
            ("--background-press", "var(--spice-button)"),
            ("--background-elevated-base", "var(--spice-button-active)"),
            ("--background-elevated-highlight", "var(--spice-button-active)"),
            ("--background-elevated-press", "var(--spice-button)"),
            ("--background-tinted-base", "var(--spice-button-active)"),
            ("--background-tinted-highlight", "var(--spice-button-active)"),
            ("--background-tinted-press", "var(--spice-button)"),
        ] + ["--text-base", "--text-subdued", "--text-bright-accent", "--essential-base", "--essential-subdued",
             "--essential-bright-accent", "--decorative-base", "--parents-essential-base"].map { ($0, onAccent) }
        // `!important` because Spotify's stylesheets come after the mods' style element (and lazy ones keep coming),
        // so at the same specificity theirs would win.
        func block(_ declarations: [(String, String)]) -> String {
            declarations.map { "  \($0.0): \($0.1) !important;" }.joined(separator: "\n")
        }
        return """
        :root { \(variables.joined(separator: " ")) }
        .encore-dark-theme, .encore-dark-theme .encore-base-set, .encore-light-theme, .encore-light-theme .encore-base-set {
          color-scheme: \(isLight ? "light" : "dark") !important;
        \(block(base))
        }
        .encore-dark-theme .encore-bright-accent-set, .encore-light-theme .encore-bright-accent-set,
        .encore-dark-theme .encore-positive-set, .encore-light-theme .encore-positive-set {
          color-scheme: \(accent.readableText.r == 0 ? "light" : "dark") !important;
        \(block(onButton))
        }
        html, body { background-color: var(--spice-sidebar) !important; }
        [data-testid="root"] > div:has(> #global-nav-bar), #global-nav-bar, #Desktop_LeftSidebar_Id {
          background-color: var(--spice-sidebar) !important;
        }
        div:has(> [data-testid="now-playing-bar"]) { background-color: var(--spice-player) !important; }
        :root a:not([data-encore-id], .button-styled-link) { color: inherit; }
        :root .encore-internal-color-text-base { color: var(--text-base); }
        :root .encore-internal-color-text-subdued { color: var(--text-subdued); }
        ::selection { background-color: rgba(var(--spice-rgb-button), 0.35); }
        """ + (isLight ? lightFixes : "")
    }

    /// Light schemes only. Spotify colors each album, playlist and the home page's header from its cover (inline
    /// `--background-base` and friends on the header's background layers) and paints that header's text a fixed
    /// white, which a dark scheme can live with and a light one can't. Here headers take the scheme's colors and
    /// their text its text colors, through `data-testid`s.
    private var lightFixes: String {
        let header: [(String, String)] = [
            ("--background-base", "var(--spice-main-elevated)"),
            ("--background-base-min-contrast", "var(--spice-main-elevated)"),
            ("--background-base-70", "rgba(var(--spice-rgb-main-elevated), 0.7)"),
            ("--background-highlight", "var(--spice-highlight)"), ("--background-press", "var(--spice-shadow)"),
            ("--background-elevated-base", "var(--spice-main-elevated)"),
            ("--background-elevated-highlight", "var(--spice-highlight-elevated)"),
            ("--text-base", "var(--spice-text)"), ("--text-subdued", "var(--spice-subtext)"),
            ("--text-bright-accent", "var(--spice-button)"), ("--essential-base", "var(--spice-text)"),
            ("--essential-subdued", "var(--spice-button-disabled)"),
            ("--essential-bright-accent", "var(--spice-button-active)"), ("--decorative-base", "var(--spice-text)"),
            ("--decorative-subdued", "var(--spice-card)"),
        ]
        return """

        #main-view [style*="--background-base"] { \(header.map { "\($0.0): \($0.1) !important;" }.joined(separator: " ")) }
        .main-view-container__scroll-node-child > main > div > div[style*="background-color"] {
          background-image: linear-gradient(rgba(var(--spice-rgb-main), 0.6) 0, var(--spice-main) 100%) !important;
        }
        [data-testid="entity-header"] { color: var(--spice-text) !important; }
        [data-testid="entity-header"] * { color: inherit !important; }
        [data-testid="entity-header"] .encore-internal-color-text-subdued,
        [data-testid="entity-header"] [data-testid="release-date"] { color: var(--spice-subtext) !important; }
        [data-testid="topbar-content"] [class*="encore-text-"] { color: var(--spice-text) !important; }
        """
    }
}

/// A color from a `color.ini`: "rrggbb", "#rgb", "rrggbbaa" (alpha is dropped) or "r,g,b", as Spicetify reads them.
public struct SpicetifyRGB: Equatable, Sendable {
    public let r: Int
    public let g: Int
    public let b: Int

    public init(r: Int, g: Int, b: Int) {
        self.r = min(max(r, 0), 255)
        self.g = min(max(g, 0), 255)
        self.b = min(max(b, 0), 255)
    }

    public init?(_ text: String) {
        var value = text.trimmingCharacters(in: .whitespaces)
        if value.contains(",") {
            let parts = value.split(separator: ",").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard parts.count == 3, let r = parts[0], let g = parts[1], let b = parts[2],
                  [r, g, b].allSatisfy({ (0...255).contains($0) }) else { return nil }
            self.init(r: r, g: g, b: b)
            return
        }
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.allSatisfy(\.isHexDigit) else { return nil }
        switch value.count {
        case 3: value = value.map { "\($0)\($0)" }.joined()
        case 6: break
        case 8: value = String(value.prefix(6))
        default: return nil
        }
        guard let number = Int(value, radix: 16) else { return nil }
        self.init(r: number >> 16 & 0xff, g: number >> 8 & 0xff, b: number & 0xff)
    }

    /// Lowercase "rrggbb".
    public var hex: String { String(format: "%02x%02x%02x", r, g, b) }

    /// Relative luminance (WCAG), 0 for black to 1 for white.
    public var luminance: Double {
        func channel(_ value: Int) -> Double {
            let c = Double(value) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// Black or white, whichever reads better on this color (play buttons, chips).
    public var readableText: SpicetifyRGB {
        let onBlack = (luminance + 0.05) / 0.05
        let onWhite = 1.05 / (luminance + 0.05)
        return onBlack >= onWhite ? SpicetifyRGB(r: 0, g: 0, b: 0) : SpicetifyRGB(r: 255, g: 255, b: 255)
    }
}
