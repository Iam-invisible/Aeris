import Foundation
import Testing
@testable import BrowserCore

@Suite("Places")
struct PlacesTests {
    @Test func oldSpacesGetAGuessedPlace() throws {
        let json = #"[{"id":"5A1E0000-0000-4000-8000-000000000001","name":"Home","icon":"wisp.home","color":"breeze","isolatesData":false},"# +
            #"{"id":"6A1E0000-0000-4000-8000-000000000002","name":"Bio 101","icon":"wisp.spark","color":"mint"},"# +
            #"{"id":"7A1E0000-0000-4000-8000-000000000003","name":"Side project","icon":"wisp.spark","color":"ocean"}]"#
        let spaces = try JSONDecoder().decode([Space].self, from: Data(json.utf8))
        #expect(spaces.map(\.place) == [.everyday, .study, .dev])
    }

    @Test func placeRoundTrips() throws {
        let space = Space(name: "Calc", place: .study)
        let decoded = try JSONDecoder().decode(Space.self, from: JSONEncoder().encode(space))
        #expect(decoded == space)
    }

    @Test func unknownPlaceFallsBackToAGuess() throws {
        let json = #"{"id":"6A1E0000-0000-4000-8000-000000000002","name":"Code","icon":"wisp.code","color":"mint","place":"gaming"}"#
        #expect(try JSONDecoder().decode(Space.self, from: Data(json.utf8)).place == .dev)
    }

    @Test func guesses() {
        #expect(SpacePlace.guess(name: "Chem homework", icon: "wisp.spark") == .study)
        #expect(SpacePlace.guess(name: "Personal", icon: "wisp.heart") == .everyday)
        #expect(SpacePlace.guess(name: "Anything", icon: "wisp.code") == .dev)
    }

    @Test func settingsKeepDiscoveryAndPlaceLooks() throws {
        var settings = BrowserSettings()
        settings.placeLooks = false
        settings.discovery.markUsed(.quizMe)
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.placeLooks == false)
        #expect(decoded.discovery.used.contains(.quizMe))
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).placeLooks)
    }

    // MARK: Tools by place

    @Test func devPlaceListsDevToolsFirst() {
        let tools = ToolSearch.ordered(for: .dev)
        #expect(tools.first == .webInspector)
        #expect(ToolSearch.ordered(for: .study).first == .quizMe)
        #expect(Set(tools) == Set(WispTool.allCases))
    }

    @Test func slashListsToolsInThePlacesOrder() {
        let study = ToolSearch.matches("/", in: ToolSearch.ordered(for: .study), limit: 3)
        #expect(study.allSatisfy { $0.category == .study })
        let dev = ToolSearch.matches("/", in: ToolSearch.ordered(for: .dev), limit: 3)
        #expect(dev == [.webInspector, .hardReload, .copyMarkdownLink])
    }

    @Test func devWordsFindDevTools() {
        #expect(ToolSearch.matches("devtools").first == .webInspector)
        #expect(ToolSearch.matches("console").first == .webInspector)
        #expect(ToolSearch.matches("markdown").first == .copyMarkdownLink)
        #expect(ToolSearch.matches("/insp").first == .webInspector)
    }

    // MARK: Suggestions by place

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func localhostSuggestsTheInspector() throws {
        let facts = PageFacts(url: URL(string: "http://localhost:5173/")!)
        let suggestion = ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: { _ in true },
                                                  now: now, place: .dev)
        #expect(suggestion?.tool == .webInspector)
        #expect(ToolSuggester.isLocalDevSite(URL(string: "http://myapp.test")!))
        #expect(!ToolSuggester.isLocalDevSite(URL(string: "https://example.com")!))
    }

    @Test func studyPlaceOffersQuizOnAnyArticle() {
        let facts = PageFacts(url: URL(string: "https://www.nytimes.com/2026/11/30/science/cells.html")!, isArticle: true)
        let study = ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: { _ in true }, now: now, place: .study)
        let everyday = ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: { _ in true }, now: now, place: .everyday)
        #expect(study?.tool == .quizMe)
        #expect(everyday?.tool == .reader)
    }

    @Test func devPlaceNeverOffersQuiz() {
        let facts = PageFacts(url: URL(string: "https://en.wikipedia.org/wiki/Mitochondrion")!, isArticle: true)
        let dev = ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: { _ in true }, now: now, place: .dev)
        #expect(dev?.tool == .reader)
    }

    @Test func studyHintsStayOutOfDev() {
        let context = HintContext(launches: 3, isOnStartPage: true, place: .dev)
        var state = DiscoveryState()
        state.dismiss(FirstUseHint.commandBarTools.id)
        #expect(FirstUseHint.next(state: state, context: context, now: now) != .studySession)
    }

    // MARK: Dev desk

    @Test func devDeskPicksServersReposAndDocs() {
        func entry(_ id: Int64, _ url: String, _ title: String, minutesAgo: Double) -> HistoryEntry {
            HistoryEntry(id: id, url: URL(string: url)!, title: title, visitCount: 1, typedCount: 0,
                         lastVisit: now.addingTimeInterval(-minutesAgo * 60))
        }
        let entries = [
            entry(1, "http://localhost:3000/dashboard", "App", minutesAgo: 5),
            entry(2, "http://localhost:3000/settings", "App", minutesAgo: 6),
            entry(3, "http://127.0.0.1:5173/", "Vite", minutesAgo: 90),
            entry(4, "https://github.com/acme/widgets/pull/42", "PR", minutesAgo: 10),
            entry(5, "https://github.com/settings/profile", "Settings", minutesAgo: 1),
            entry(6, "https://github.com/acme/widgets/issues", "Issues", minutesAgo: 20),
            entry(7, "https://developer.mozilla.org/en-US/docs/Web/API/fetch", "fetch() - Web APIs | MDN", minutesAgo: 30),
            entry(8, "https://stackoverflow.com/search?q=swift", "Search", minutesAgo: 2),
            entry(9, "https://www.youtube.com/watch?v=abc", "Music", minutesAgo: 1),
        ]
        let desk = DevDesk.from(entries, now: now)
        #expect(desk.servers.map(\.title) == ["localhost:3000", "127.0.0.1:5173"])
        #expect(desk.servers.first?.url.absoluteString == "http://localhost:3000/")
        #expect(desk.servers.first?.detail == "5 min ago")
        #expect(desk.repos.map(\.title) == ["acme/widgets"])
        #expect(desk.docs.map(\.title) == ["fetch()"])
        #expect(desk.docs.first?.detail == "MDN")
        #expect(DevDesk.from([], now: now).isEmpty)
    }

    // MARK: Setup

    @Test func firstPickTurnsHomeIntoThatPlace() {
        var added: Set<UUID> = []
        let spaces = PlaceSetup.spaces([Space.home], setting: .study, on: true, added: &added)
        #expect(spaces.count == 1)
        #expect(spaces[0].place == .study)
        #expect(spaces[0].icon == "wisp.study")
        #expect(added.isEmpty)
    }

    @Test func secondPickAddsASpaceAndUntickingRemovesIt() {
        var added: Set<UUID> = []
        var spaces = PlaceSetup.spaces([Space.home], setting: .study, on: true, added: &added)
        spaces = PlaceSetup.spaces(spaces, setting: .dev, on: true, added: &added)
        #expect(spaces.map(\.place) == [.study, .dev])
        #expect(spaces[1].name == "Projects")
        spaces = PlaceSetup.spaces(spaces, setting: .dev, on: false, added: &added)
        #expect(spaces.map(\.place) == [.study])
        spaces = PlaceSetup.spaces(spaces, setting: .study, on: false, added: &added)
        #expect(spaces.map(\.place) == [.everyday])
        #expect(spaces[0].icon == "wisp.home")
    }

    @Test func pickingTwiceChangesNothing() {
        var added: Set<UUID> = []
        let once = PlaceSetup.spaces([Space.home], setting: .dev, on: true, added: &added)
        #expect(PlaceSetup.spaces(once, setting: .dev, on: true, added: &added) == once)
    }

    // MARK: Voice

    @Test func studyLineSaysWhatsWaiting() {
        #expect(PlaceVoice.line(for: .study, hour: 9, cardsDue: 12, lecture: nil) == "Good morning! 12 cards due.")
        #expect(PlaceVoice.line(for: .study, hour: 9, cardsDue: 1, lecture: "“Lecture 12”") ==
            "Good morning! 1 card due & “Lecture 12” waiting.")
        #expect(PlaceVoice.line(for: .study, hour: 9, cardsDue: 0, lecture: nil) == "Good morning! Nothing due. Fresh page.")
        #expect(PlaceVoice.line(for: .study, hour: 9, cardsDue: 3, lecture: nil, studyingMinutesLeft: 18)
            .hasPrefix("Studying. 18 min"))
        #expect(PlaceVoice.heading(for: .dev, date: now) == "Back to building.")
    }
}
