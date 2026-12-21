import Foundation
import Testing
@testable import BrowserCore

@Suite("Bangs")
struct BangTests {
    private let yt = BangCatalog.bang(for: "yt", custom: [])!
    private let window = UUID()

    // MARK: Bang

    @Test func initNormalizesTrigger() {
        let bang = Bang(trigger: "  !MyWiki ", name: "My wiki", template: "https://wiki.example.com/?q=%s")
        #expect(bang.trigger == "mywiki")
        #expect(bang.id == "mywiki")
        #expect(bang.host == "wiki.example.com")
    }

    @Test func decodingNormalizesTrigger() throws {
        let json = #"{"trigger":"!EX","name":"Example","template":"https://example.com/?q=%s"}"#
        let bang = try JSONDecoder().decode(Bang.self, from: Data(json.utf8))
        #expect(bang.trigger == "ex")
        let roundTrip = try JSONDecoder().decode(Bang.self, from: JSONEncoder().encode(bang))
        #expect(roundTrip == bang)
    }

    @Test func encodesQueryLikeTheSearchEngine() {
        #expect(yt.url(for: "funny cats")?.absoluteString
            == "https://www.youtube.com/results?search_query=funny%20cats")
        #expect(yt.url(for: "a & b+c=d")?.absoluteString
            == "https://www.youtube.com/results?search_query=a%20%26%20b%2Bc%3Dd")
        #expect(yt.url(for: "café 日本")?.absoluteString
            == "https://www.youtube.com/results?search_query=caf%C3%A9%20%E6%97%A5%E6%9C%AC")
        #expect(yt.url(for: "100% #1?/x")?.absoluteString
            == "https://www.youtube.com/results?search_query=100%25%20%231%3F%2Fx")
        // Same encoding as SearchEngine, so a Google bang and the Google engine agree.
        let google = BangCatalog.bang(for: "g", custom: [])!
        let query = "swift & c++ ünïcode"
        #expect(google.url(for: query) == SearchEngine.google.searchURL(for: query))
    }

    @Test func emptyQueryOpensHomePage() {
        #expect(yt.url(for: "")?.absoluteString == "https://www.youtube.com/")
        #expect(yt.url(for: "   ")?.absoluteString == "https://www.youtube.com/")
        let local = Bang(trigger: "dev", name: "Dev", template: "http://localhost:8080/search?q=%s")
        #expect(local.url(for: "")?.absoluteString == "http://localhost:8080/")
    }

    @Test func validity() {
        #expect(Bang(trigger: "ok", name: "OK", template: "https://example.com/?q=%s").isValid)
        #expect(Bang(trigger: "a.b_c-1", name: "OK", template: "http://example.com/%s").isValid)
        #expect(!Bang(trigger: "", name: "Empty", template: "https://example.com/?q=%s").isValid)
        #expect(!Bang(trigger: "!", name: "Bang only", template: "https://example.com/?q=%s").isValid)
        #expect(!Bang(trigger: "two words", name: "Space", template: "https://example.com/?q=%s").isValid)
        #expect(!Bang(trigger: "émoji", name: "Accent", template: "https://example.com/?q=%s").isValid)
        #expect(!Bang(trigger: "noq", name: "No placeholder", template: "https://example.com/").isValid)
        #expect(!Bang(trigger: "ftp", name: "FTP", template: "ftp://example.com/?q=%s").isValid)
        #expect(!Bang(trigger: "js", name: "Script", template: "javascript:alert('%s')").isValid)
        #expect(!Bang(trigger: "nohost", name: "No host", template: "https:///?q=%s").isValid)
        #expect(!Bang(trigger: "junk", name: "Junk", template: "not a url %s").isValid)
    }

    // MARK: Catalog

    @Test func catalogHasUniqueValidTriggers() {
        let triggers = BangCatalog.builtIn.map(\.trigger)
        #expect(Set(triggers).count == triggers.count)
        #expect(BangCatalog.builtIn.count >= 60)
        for bang in BangCatalog.builtIn {
            #expect(bang.isValid, "\(bang.trigger) is invalid")
            #expect(bang.url(for: "test query") != nil, "\(bang.trigger) has no URL")
            #expect(bang.template.hasPrefix("https://"), "\(bang.trigger) isn't https")
        }
        for required in ["g", "ddg", "b", "k", "brave", "yt", "w", "wt", "gh", "so", "r", "a", "maps", "m",
                         "gi", "gn", "imdb", "x", "tw", "npm", "pypi", "mdn", "swift", "apple", "hn", "translate",
                         "gt", "wa", "spotify", "ebay", "etsy", "li", "pin", "am", "arxiv", "scholar", "d", "th",
                         "ud", "tmdb"] {
            #expect(BangCatalog.bang(for: required, custom: []) != nil, "missing !\(required)")
        }
    }

    @Test func lookupIgnoresCaseAndBangMark() {
        #expect(BangCatalog.bang(for: "YT", custom: []) == yt)
        #expect(BangCatalog.bang(for: "!yt", custom: []) == yt)
        #expect(BangCatalog.bang(for: "zzz", custom: []) == nil)
        #expect(BangCatalog.bang(for: "", custom: []) == nil)
    }

    @Test func customOverridesBuiltIn() {
        let mine = Bang(trigger: "yt", name: "Invidious", template: "https://invidious.example/search?q=%s")
        #expect(BangCatalog.bang(for: "yt", custom: [mine]) == mine)
        let all = BangCatalog.all(custom: [mine])
        #expect(all.first == mine)
        #expect(all.filter { $0.trigger == "yt" } == [mine])
        #expect(all.count == BangCatalog.builtIn.count)
    }

    @Test func invalidCustomBangsAreIgnored() {
        let broken = Bang(trigger: "yt", name: "Broken", template: "https://example.com/")
        let spaced = Bang(trigger: "my site", name: "Spaced", template: "https://example.com/?q=%s")
        #expect(BangCatalog.bang(for: "yt", custom: [broken]) == yt)
        #expect(BangCatalog.bang(for: "my site", custom: [spaced]) == nil)
        #expect(BangCatalog.all(custom: [broken, spaced]).count == BangCatalog.builtIn.count)
    }

    @Test func allListsCustomFirstThenBuiltInsSorted() {
        let zed = Bang(trigger: "zed", name: "Zed", template: "https://zed.example/?q=%s")
        let alpha = Bang(trigger: "alpha", name: "Alpha", template: "https://alpha.example/?q=%s")
        let all = BangCatalog.all(custom: [zed, alpha])
        #expect(Array(all.prefix(2)) == [alpha, zed])
        let builtIns = Array(all.dropFirst(2)).map(\.trigger)
        #expect(builtIns == builtIns.sorted())
    }

    // MARK: Parser

    @Test func matchesBangAnywhere() {
        #expect(BangParser.match("!yt cats", custom: []) == .init(bang: yt, query: "cats"))
        #expect(BangParser.match("cats !yt", custom: []) == .init(bang: yt, query: "cats"))
        #expect(BangParser.match("!YT  funny   cats ", custom: []) == .init(bang: yt, query: "funny cats"))
        #expect(BangParser.match("funny !yt cats", custom: []) == .init(bang: yt, query: "funny cats"))
        #expect(BangParser.match("!yt", custom: [])?.query == "")
        #expect(BangParser.match("!yt cats", custom: [])?.url?.absoluteString
            == "https://www.youtube.com/results?search_query=cats")
    }

    @Test func firstKnownBangWins() {
        let match = BangParser.match("!zzz !w !yt cats", custom: [])
        #expect(match?.bang.trigger == "w")
        #expect(match?.query == "!zzz !yt cats")
    }

    @Test func unknownOrMalformedBangsDontMatch() {
        #expect(BangParser.match("!zzz cats", custom: []) == nil)
        #expect(BangParser.match("hello!", custom: []) == nil)
        #expect(BangParser.match("!", custom: []) == nil)
        #expect(BangParser.match("! cats", custom: []) == nil)
        #expect(BangParser.match("cats!yt", custom: []) == nil)
        #expect(BangParser.match("plain text", custom: []) == nil)
        #expect(BangParser.match("", custom: []) == nil)
    }

    @Test func matchesCustomBang() {
        let mine = Bang(trigger: "wisp", name: "Wisp docs", template: "https://docs.example/?q=%s")
        #expect(BangParser.match("!wisp tabs", custom: [mine]) == .init(bang: mine, query: "tabs"))
        #expect(BangParser.match("!wisp tabs", custom: []) == nil)
    }

    @Test func completionsOrdering() {
        let g = BangParser.completions(for: "!g", custom: [], limit: 20).map(\.trigger)
        #expect(g.first == "g")
        #expect(g.contains("gh") && g.contains("gi") && g.contains("genius"))
        let lengths = g.dropFirst().map(\.count)
        #expect(lengths == lengths.sorted())
        // Same length: alphabetical.
        let twoLetter = g.filter { $0.count == 2 }
        #expect(twoLetter == twoLetter.sorted())

        #expect(BangParser.completions(for: "!g", custom: []).count == 6)
        #expect(BangParser.completions(for: " !Y ", custom: []).map(\.trigger) == ["yt", "ytm", "yelp"])
        let mine = Bang(trigger: "yy", name: "Mine", template: "https://mine.example/?q=%s")
        #expect(BangParser.completions(for: "!y", custom: [mine]).map(\.trigger) == ["yt", "yy", "ytm", "yelp"])
    }

    @Test func noCompletionsOutsideALoneBangToken() {
        #expect(BangParser.completions(for: "!", custom: []).isEmpty)
        #expect(BangParser.completions(for: "!yt cats", custom: []).isEmpty)
        #expect(BangParser.completions(for: "yt", custom: []).isEmpty)
        #expect(BangParser.completions(for: "!zzz", custom: []).isEmpty)
        #expect(BangParser.completions(for: "", custom: []).isEmpty)
    }

    // MARK: Command bar

    @Test func bangRowComesFirstWithoutSearchRow() {
        let history = [HistoryEntry(id: 1, url: URL(string: "https://cats.example")!, title: "Cats", visitCount: 3,
                                    typedCount: 0, lastVisit: .now)]
        let rows = CommandSuggestionBuilder.suggestions(
            for: "!yt cats", sources: .init(openTabs: [], history: history, searchSuggestions: ["!yt cats videos"]),
            engine: .google, bangs: [])
        #expect(rows.first == .bang(yt, query: "cats"))
        #expect(rows.first?.id == "bang:yt:cats")
        #expect(!rows.contains { if case .search = $0 { true } else { false } })
        #expect(!rows.contains { if case .searchSuggestion = $0 { true } else { false } })
        #expect(rows.contains(.page(url: URL(string: "https://cats.example")!, title: "Cats", source: .history)))
    }

    @Test func historyAndTabsFilterOnTheBangQuery() {
        let tab = OpenTabInfo(windowID: window, tabID: UUID(), title: "Cute cats", url: URL(string: "https://c.example"))
        let rows = CommandSuggestionBuilder.suggestions(
            for: "cats !yt", sources: .init(openTabs: [tab]), engine: .google, bangs: [])
        #expect(rows == [.bang(yt, query: "cats"), .switchToTab(tab)])
    }

    @Test func nilBangsLeavesBehaviourUnchanged() {
        let sources = CommandSuggestionSources(openTabs: [], searchSuggestions: ["!yt cats videos"])
        let off = CommandSuggestionBuilder.suggestions(for: "!yt cats", sources: sources, engine: .google)
        #expect(off == CommandSuggestionBuilder.suggestions(for: "!yt cats", sources: sources, engine: .google,
                                                            bangs: nil))
        #expect(off.first == .search(query: "!yt cats", engine: .google))
        #expect(!off.contains { if case .bang = $0 { true } else { false } })
    }

    @Test func unknownBangIsAPlainSearch() {
        let rows = CommandSuggestionBuilder.suggestions(
            for: "!zzz cats", sources: .init(openTabs: []), engine: .duckDuckGo, bangs: [])
        #expect(rows == [.search(query: "!zzz cats", engine: .duckDuckGo)])
    }

    @Test func completionRowsComeBeforeNormalRows() {
        let rows = CommandSuggestionBuilder.suggestions(
            for: "!y", sources: .init(openTabs: []), engine: .google, bangs: [])
        let ytm = BangCatalog.bang(for: "ytm", custom: [])!
        let yelp = BangCatalog.bang(for: "yelp", custom: [])!
        #expect(rows == [.bang(yt, query: ""), .bang(ytm, query: ""), .bang(yelp, query: ""),
                         .search(query: "!y", engine: .google)])
    }

    @Test func exactBangWithoutQueryListsItFirstThenOtherCompletions() {
        let rows = CommandSuggestionBuilder.suggestions(
            for: "!yt", sources: .init(openTabs: []), engine: .google, bangs: [])
        let ytm = BangCatalog.bang(for: "ytm", custom: [])!
        #expect(rows == [.bang(yt, query: ""), .bang(ytm, query: "")])
    }
}
