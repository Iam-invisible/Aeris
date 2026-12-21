import Foundation
import Testing
@testable import BrowserCore

@Suite struct SpicetifyTests {
    static let sleekINI = """
    ; A comment
    [Bladerunner]
    text               = DE4747
    subtext            = c2c2c2   ; trailing comment
    main               = 1C1A1A
    sidebar            = #141313
    button             = de4747
    button-active      = fff
    misc               = 255,0,128
    nonsense           = notacolor
    bad key!           = ffffff

    # Another comment
    [Coral]
    main = 15171a
    text = ffffff

    [Empty]
    """

    // MARK: color.ini

    @Test func readsEverySectionAndSkipsWhatIsNotAColor() {
        let schemes = SpicetifyColorScheme.schemes(fromINI: Self.sleekINI)
        #expect(schemes.map(\.name) == ["Bladerunner", "Coral"])
        let blade = schemes[0]
        #expect(blade.colors["text"] == "de4747")
        #expect(blade.colors["subtext"] == "c2c2c2")
        #expect(blade.colors["sidebar"] == "141313")
        #expect(blade.colors["button-active"] == "ffffff")
        #expect(blade.colors["misc"] == "ff0080")
        #expect(blade.colors["nonsense"] == nil && blade.colors.count == 7)
    }

    @Test func linesBeforeAnySectionAreADefaultScheme() {
        let schemes = SpicetifyColorScheme.schemes(fromINI: "main = 000000\ntext = ffffff")
        #expect(schemes.map(\.name) == ["Default"])
    }

    @Test func colorsParseLikeSpicetify() {
        #expect(SpicetifyRGB("#ABC")?.hex == "aabbcc")
        #expect(SpicetifyRGB("11223344")?.hex == "112233")
        #expect(SpicetifyRGB(" 10, 20 ,30 ")?.hex == "0a141e")
        #expect(SpicetifyRGB("300,0,0") == nil)
        #expect(SpicetifyRGB("12345") == nil)
        #expect(SpicetifyRGB("${xrdb:color0}") == nil)
    }

    @Test func missingKeysBorrowFromRelatedOnesThenSpotify() {
        let scheme = SpicetifyColorScheme(name: "Short", colors: ["main": "202020", "button": "ff0000", "text": "eeeeee"])
        #expect(scheme.color("sidebar").hex == "202020") // borrows main, not Spotify's black
        #expect(scheme.color("button-active").hex == "ff0000")
        #expect(scheme.color("notification-error").hex == "e22134") // nothing related: Spotify's own
    }

    // MARK: CSS

    @Test func cssPointsSpotifysThemeAtTheSpiceColors() {
        let scheme = SpicetifyColorScheme.schemes(fromINI: Self.sleekINI)[0]
        let css = scheme.css
        #expect(css.contains("--spice-main: #1c1a1a; --spice-rgb-main: 28,26,26;"))
        #expect(css.contains("--background-base: var(--spice-main) !important;"))
        #expect(css.contains("--text-subdued: var(--spice-subtext) !important;"))
        #expect(css.contains("#global-nav-bar") && css.contains("[data-testid=\"now-playing-bar\"]"))
        #expect(css.contains("color-scheme: dark !important;"))
        // White play button: black on it.
        #expect(css.contains("--text-base: #000000 !important;"))
        // Every standard key gets a variable, set or not.
        for key in SpicetifyColorScheme.keys { #expect(css.contains("--spice-\(key):"), "\(key)") }
    }

    @Test func lightSchemesSayLightAndRecolorCoverHeaders() {
        let latte = ModCatalog.mod(id: "spotify.catppuccinLatte")!.css!
        #expect(latte.contains("color-scheme: light !important;"))
        #expect(latte.contains("[data-testid=\"entity-header\"]"))
        // Dark schemes keep Spotify's cover-colored headers, whose white text reads fine on them.
        let mocha = ModCatalog.mod(id: "spotify.catppuccinMocha")!.css!
        #expect(!mocha.contains("entity-header") && !mocha.contains("--background-base-70"))
    }

    @Test func extraKeysBecomeVariablesForUserCSS() {
        let scheme = SpicetifyColorScheme(name: "X", colors: ["main": "000000", "sidebar-text": "abcdef"])
        #expect(scheme.css.contains("--spice-sidebar-text: #abcdef;"))
    }

    @Test func builtInThemesAreForTheWebPlayerAndSetEveryKey() {
        let themes = ModCatalog.mods(of: .spotifyTheme)
        #expect(themes.count >= 6)
        for theme in themes {
            #expect(theme.sites == ["open.spotify.com"] && theme.worksOn == "open.spotify.com")
            guard case .spotifyTheme(let scheme, _) = theme.effect else { Issue.record("\(theme.id)"); continue }
            #expect(Set(scheme.colors.keys) == Set(SpicetifyColorScheme.keys), "\(theme.id)")
        }
        let sheets = ModStylesheets.sheets(for: [themes[0]])
        #expect(sheets.keys.sorted() == ["open.spotify.com"])
        #expect(ModStylesheets.css(forHost: "open.spotify.com", in: sheets).contains("--spice-main"))
        #expect(ModStylesheets.css(forHost: "spotify.com", in: sheets).isEmpty)
    }

    @Test func styledThemesAddTheirOwnCSSAndOnlyMoveWithMotionOn() throws {
        let hooks = ["turntable": "cover-art-container", "retrowave": "#main-view::after",
                     "terminal": "ui-monospace", "floating": "--panel-gap"]
        for (id, hook) in hooks {
            let mod = try #require(ModCatalog.mod(id: "spotify.\(id)"))
            guard case .spotifyTheme(let scheme, let userCSS) = mod.effect else { Issue.record("\(id)"); continue }
            #expect(userCSS.contains(hook), "\(id)")
            // The colors come first, the theme's own touches after them.
            let css = try #require(mod.css)
            #expect(css.hasPrefix(scheme.css) && css.hasSuffix(userCSS), "\(id)")
            // Anything that keeps moving sits behind Reduce Motion.
            for animated in userCSS.components(separatedBy: "animation:").dropFirst() {
                let before = userCSS[..<userCSS.range(of: "animation:" + animated)!.lowerBound]
                #expect(before.contains("prefers-reduced-motion: no-preference"), "\(id)")
            }
        }
        // Turntable's record only spins while a song plays.
        let turntable = try #require(ModCatalog.mod(id: "spotify.turntable")?.css)
        #expect(turntable.contains("paused") && turntable.contains("animation-play-state: running"))
        #expect(turntable.contains(#"path[d^="M2.7 1a"]"#))
    }

    // MARK: Imported themes

    @Test func importedThemeNeedsColorsOrCSS() {
        #expect(SpicetifyTheme(name: "Nothing", colorINI: "; just a comment", userCSS: "  ") == nil)
        let cssOnly = SpicetifyTheme(name: "Only CSS", colorINI: nil, userCSS: ".x { color: var(--spice-text) }")
        #expect(cssOnly?.schemes.isEmpty == true)
        #expect(cssOnly?.mod.css?.contains("--spice-text: #ffffff") == true)
        #expect(cssOnly?.mod.css?.hasSuffix(".x { color: var(--spice-text) }") == true)
        let huge = SpicetifyTheme(name: "Huge", colorINI: nil, userCSS: String(repeating: "a", count: 300_000))
        #expect(huge?.userCSS.utf8.count == SpicetifyTheme.maxUserCSSBytes)
    }

    @Test func importInstallsReplacesTheOtherThemeAndUninstallForgets() throws {
        var settings = ModSettings()
        settings.set("spotify.nord", on: true)
        settings.set("style.highlighter", on: true)
        let theme = try #require(SpicetifyTheme(name: "Sleek", colorINI: Self.sleekINI, userCSS: ".a{}"))
        settings.importSpotifyTheme(theme)
        let id = ModCatalog.importedSpotifyThemeID
        #expect(settings.isOn(id) && !settings.isOn("spotify.nord") && settings.isInstalled("spotify.nord"))
        #expect(settings.active(.spotifyTheme)?.title == "Sleek (Bladerunner)")
        #expect(settings.pageMods.map(\.id) == ["style.highlighter", id])

        settings.pickSpotifyScheme("Coral")
        #expect(settings.look(id: id)?.title == "Sleek (Coral)")
        settings.pickSpotifyScheme("Gone")
        #expect(settings.importedSpotifyTheme?.schemeName == "Coral")

        settings.uninstall(id)
        #expect(settings.importedSpotifyTheme == nil && settings.look(id: id) == nil && !settings.isInstalled(id))
        settings.set(id, on: true)
        #expect(!settings.isOn(id))
    }

    @Test func importedThemeSurvivesSavingAndLoading() throws {
        var settings = ModSettings()
        settings.importSpotifyTheme(try #require(SpicetifyTheme(name: "Sleek", colorINI: Self.sleekINI, userCSS: nil)))
        settings.pickSpotifyScheme("Coral")
        let loaded = try JSONDecoder().decode(ModSettings.self, from: JSONEncoder().encode(settings))
        #expect(loaded == settings)
        #expect(loaded.enabledMods.map(\.title) == ["Sleek (Coral)"])
        // A file from before themes still loads.
        let old = try JSONDecoder().decode(ModSettings.self, from: Data(#"{"enabledIDs":["filter.dim"]}"#.utf8))
        #expect(old.importedSpotifyTheme == nil && old.isOn("filter.dim"))
    }
}
