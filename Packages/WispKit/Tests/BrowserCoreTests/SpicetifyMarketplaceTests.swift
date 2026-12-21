import Foundation
import Testing
@testable import BrowserCore

@Suite struct SpicetifyMarketplaceTests {
    private let map = SpicetifyClassMap(json: Data("""
    {"Hash1aaaaaa": "main-nowPlayingBar-container", "Hash2bbbbbb": "main-nowPlayingBar-container",
     "Hash3cccccc": "main-trackList-trackListRow", "not a class!": "bad"}
    """.utf8))!

    // MARK: Class map

    @Test func readsTheMapBackwardsAndSkipsJunk() {
        #expect(map.hashes["main-nowPlayingBar-container"] == ["Hash1aaaaaa", "Hash2bbbbbb"])
        #expect(map.hashes["bad"] == nil)
        #expect(SpicetifyClassMap(json: Data("[]".utf8)) == nil)
    }

    @Test func translatesClassesInSelectorsOnly() {
        let css = """
        .main-nowPlayingBar-container > h1.main-trackList-trackListRow:hover { opacity: .5; margin: 1.5em; }
        .unknown-thing { background: url(img/.main-trackList-trackListRow.png); content: ".main-trackList-trackListRow"; }
        /* .main-trackList-trackListRow */
        """
        let out = map.translate(css)
        #expect(out.contains(":is(.main-nowPlayingBar-container,.Hash1aaaaaa,.Hash2bbbbbb) > h1:is(.main-trackList-trackListRow,.Hash3cccccc):hover"))
        #expect(out.contains("opacity: .5; margin: 1.5em;"))
        #expect(out.contains(".unknown-thing {"))
        #expect(out.contains("url(img/.main-trackList-trackListRow.png)"))
        #expect(out.contains("content: \".main-trackList-trackListRow\""))
        #expect(out.contains("/* .main-trackList-trackListRow */"))
        #expect(SpicetifyClassMap(hashes: [:]).translate(css) == css)
    }

    // MARK: Catalog

    @Test func readsSnippetsAndSkipsBadOnes() {
        let data = Data("""
        [{"title": "Round Covers", "description": "Rounds them", "code": ".main-cardImage-image { border-radius: 50%; }", "preview": "resources/assets/snippets/round.png"},
         {"title": "Round covers", "description": "Same title again", "code": "a{}"},
         {"title": "Empty", "code": "  "},
         {"title": "", "code": "a{}"}]
        """.utf8)
        let snippets = SpicetifyMarketplace.snippets(from: data)
        #expect(snippets.map(\.title) == ["Round Covers"])
        #expect(snippets[0].id == "round-covers" && snippets[0].modID == "spotify.snippet.round-covers")
        #expect(snippets[0].preview?.absoluteString == "https://raw.githubusercontent.com/spicetify/marketplace/main/resources/assets/snippets/round.png")
        #expect(SpicetifyMarketplace.snippets(from: Data("nope".utf8)).isEmpty)
    }

    @Test func readsSearchResultsAndTheBlocklist() {
        let search = Data("""
        {"total_count": 2, "items": [
          {"name": "Fancy", "owner": {"login": "someone"}, "default_branch": "main", "stargazers_count": 40},
          {"name": "Old", "owner": {"login": "someone"}, "default_branch": "master", "archived": true}]}
        """.utf8)
        let repos = SpicetifyMarketplace.repos(fromSearch: search)
        #expect(repos == [SpicetifyRepo(owner: "someone", name: "Fancy", branch: "main", stars: 40)])
        #expect(SpicetifyMarketplace.total(fromSearch: search) == 2)
        #expect(repos[0].manifest.absoluteString == "https://raw.githubusercontent.com/someone/Fancy/main/manifest.json")
        let blocked = SpicetifyMarketplace.blocklist(from: Data("""
        {"repos": ["// for old versions:", "https://github.com/Bad/Repo", "https://example.com/x/y"]}
        """.utf8))
        #expect(blocked == ["bad/repo"])
        #expect(SpicetifyMarketplace.communitySearchURL(page: 2).absoluteString.contains("topic:spicetify-themes"))
    }

    @Test func readsManifestsOfOneOrManyThemes() throws {
        let repo = SpicetifyRepo(owner: "someone", name: "Fancy", branch: "main", stars: 1)
        let many = Data("""
        [{"name": "Fancy", "description": "Nice", "preview": "./shots/a.png", "usercss": "Fancy/user.css",
          "schemes": "Fancy/color.ini", "include": ["theme.js"], "authors": [{"name": "Ada"}], "tags": ["dark"]},
         {"name": "Elsewhere", "usercss": "https://example.org/x/user.css", "schemes": "http://example.org/color.ini", "branch": "dev"},
         {"name": "Sneaky", "usercss": "../../etc/user.css"},
         {"name": "Nothing to theme with"}]
        """.utf8)
        let themes = SpicetifyMarketplace.themes(fromManifest: many, repo: repo)
        #expect(themes.map(\.name) == ["Fancy", "Elsewhere"])
        let fancy = themes[0]
        #expect(fancy.userCSS?.absoluteString == "https://raw.githubusercontent.com/someone/Fancy/main/Fancy/user.css")
        #expect(fancy.preview?.absoluteString == "https://raw.githubusercontent.com/someone/Fancy/main/shots/a.png")
        #expect(fancy.hasScript && fancy.authors == ["Ada"] && fancy.id == "someone/fancy/Fancy")
        #expect(fancy.matches("ada") && fancy.matches("DARK") && !fancy.matches("light"))
        #expect(themes[1].userCSS?.absoluteString == "https://example.org/x/user.css")
        #expect(themes[1].colorINI == nil && !themes[1].hasScript)

        let one = Data(#"{"name": "Solo", "schemes": "color.ini", "branch": "dev"}"#.utf8)
        let solo = try #require(SpicetifyMarketplace.themes(fromManifest: one, repo: repo).first)
        #expect(solo.colorINI?.absoluteString == "https://raw.githubusercontent.com/someone/Fancy/dev/color.ini")
    }

    // MARK: Settings

    @Test func snippetsArePageStylesForSpotifyThatMix() throws {
        var mods = ModSettings()
        let first = SpicetifySnippet(title: "Round Covers", summary: "", code: ".main-trackList-trackListRow{color:red}")
        let second = SpicetifySnippet(title: "Hide Ads", summary: "No ads", code: ".ad{display:none}")
        mods.installSpotifySnippet(first)
        mods.installSpotifySnippet(second)
        #expect(mods.isOn(first.modID) && mods.isOn(second.modID))
        let mod = try #require(mods.look(id: first.modID))
        #expect(mod.kind == .pageStyle && mod.sites == ["open.spotify.com"])
        #expect(mods.pageMods.map(\.id).contains(second.modID))
        #expect(ModStylesheets.css(forHost: "open.spotify.com", in: ModStylesheets.sheets(for: mods.pageMods)).contains(".ad{display:none}"))

        // Translating swaps in the web player's names; the original stays.
        let changed = mods.retranslateSpotifyCSS(with: map)
        #expect(changed)
        #expect(mods.look(id: first.modID)?.css?.contains("Hash3cccccc") == true)
        #expect(mods.spotifySnippets[0].code == first.code)
        let changedAgain = mods.retranslateSpotifyCSS(with: map)
        #expect(!changedAgain)

        // Getting it again replaces it; uninstalling forgets it.
        mods.installSpotifySnippet(SpicetifySnippet(title: "Round covers", summary: "v2", code: "a{}"))
        #expect(mods.spotifySnippets.count == 2 && mods.spotifySnippets[0].summary == "v2")
        mods.uninstall(first.modID)
        #expect(mods.spotifySnippets.map(\.title) == ["Hide Ads"] && !mods.isInstalled(first.modID))

        let decoded = try JSONDecoder().decode(ModSettings.self, from: JSONEncoder().encode(mods))
        #expect(decoded == mods)
    }

    @Test func marketplaceThemesAreTranslatedAndCredited() throws {
        var theme = try #require(SpicetifyTheme(name: "Fancy", colorINI: "[Dark]\ntext = ffffff\n",
                                                userCSS: ".main-nowPlayingBar-container { gap: 4px; }"))
        theme.source = URL(string: "https://github.com/someone/Fancy")
        theme.authors = ["Ada"]
        theme.translate(with: map)
        let mod = theme.mod
        #expect(mod.summary.contains("Marketplace by Ada"))
        #expect(mod.css?.contains(".Hash1aaaaaa") == true)

        // A theme saved before these fields existed still reads.
        let old = Data(#"{"name": "Old", "schemes": [], "userCSS": "a{}"}"#.utf8)
        let decoded = try JSONDecoder().decode(SpicetifyTheme.self, from: old)
        #expect(decoded.name == "Old" && decoded.authors == nil && decoded.translatedCSS == nil)
    }
}
