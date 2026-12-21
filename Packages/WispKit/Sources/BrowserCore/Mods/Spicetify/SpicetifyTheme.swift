import Foundation

/// A Spicetify theme someone imported from a folder they downloaded or installed from the Marketplace: its color
/// schemes (`color.ini`), the one they picked, and its `user.css`. Stored in `ModSettings.importedSpotifyTheme` and
/// listed as one Spotify theme mod.
///
/// Why only these two files: a Spicetify theme's colors and CSS are plain CSS on the page, which can only change how
/// Spotify looks (the same promise as every other mod). Theme scripts (`theme.js`) and Spicetify extensions are left
/// out: they call `Spicetify.Platform` and other desktop-app internals that Spicetify patches into Spotify's desktop
/// app and that the web player doesn't have, and a signed browser shouldn't run downloaded code on a page you're
/// signed in to.
///
/// A theme's `user.css` is written against the desktop app, partly with Spicetify's readable class names
/// (`.main-nowPlayingBar-container`). The web player only has Spotify's scrambled names, so the CSS is translated
/// with `SpicetifyClassMap` (`translatedCSS`); the original stays, to translate again with a newer map.
public struct SpicetifyTheme: Codable, Equatable, Sendable {
    public var name: String
    public var schemes: [SpicetifyColorScheme]
    /// The picked scheme's name; nil or a name that's gone means the first.
    public var schemeName: String?
    public var userCSS: String
    /// `userCSS` translated for the web player, once a class map was at hand.
    public var translatedCSS: String?
    /// Where it came from, for a theme from the Marketplace: its repo, and who made it.
    public var source: URL?
    /// Optional so themes saved before this decode (synthesized decoding needs every non-optional key).
    public var authors: [String]?

    /// The most `user.css` kept. The mods' page script carries it to every page, so a runaway file can't bloat them.
    public static let maxUserCSSBytes = 200_000

    /// Nil when there's nothing to theme with: no color scheme and no CSS.
    public init?(name: String, colorINI: String?, userCSS: String?) {
        // Two sections with one name would be one entry in the scheme picker; the first wins.
        var seen: Set<String> = []
        let schemes = (colorINI.map(SpicetifyColorScheme.schemes(fromINI:)) ?? []).filter { seen.insert($0.name).inserted }
        var css = (userCSS ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if css.utf8.count > Self.maxUserCSSBytes { css = String(decoding: css.utf8.prefix(Self.maxUserCSSBytes), as: UTF8.self) }
        guard !schemes.isEmpty || !css.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmed.isEmpty ? "Imported theme" : String(trimmed.prefix(60))
        self.schemes = schemes
        self.schemeName = schemes.first?.name
        self.userCSS = css
    }

    /// Translates `userCSS` with `map` (or keeps the last translation when there's no map).
    public mutating func translate(with map: SpicetifyClassMap?) {
        guard let map, !map.isEmpty, !userCSS.isEmpty else { return }
        translatedCSS = map.translate(userCSS)
    }

    /// The scheme in use: the picked one, else the first, else Spotify's own colors (a theme with only `user.css`
    /// still gets the `--spice-*` variables it uses).
    public var scheme: SpicetifyColorScheme {
        schemes.first { $0.name == schemeName } ?? schemes.first ?? SpicetifyColorScheme(name: "Spotify", colors: [:])
    }

    /// The theme as a mod in the store and the Mods menu.
    public var mod: Mod {
        let detail = schemes.count > 1 ? " (\(scheme.name))" : ""
        let what = "its colors\(userCSS.isEmpty ? "" : " and user.css")"
        let by = (authors ?? []).isEmpty ? "" : " by \(ListFormatter.localizedString(byJoining: authors ?? []))"
        return Mod(id: ModCatalog.importedSpotifyThemeID, title: name + detail,
                   summary: source == nil ? "A Spicetify theme you imported: \(what), on Spotify's web player."
                       : "A Spicetify theme from the Marketplace\(by): \(what), on Spotify's web player.",
                   symbol: "square.and.arrow.down.on.square", effect: .spotifyTheme(scheme, userCSS: translatedCSS ?? userCSS))
    }
}
