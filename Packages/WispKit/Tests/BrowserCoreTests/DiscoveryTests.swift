import Foundation
import Testing
@testable import BrowserCore

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
private func url(_ text: String) -> URL { URL(string: text)! }
private let allOn: @Sendable (WispTool) -> Bool = { _ in true }

// MARK: - Tools

@Suite struct WispToolTests {
    @Test func everyToolHasCopyAndKeywords() {
        for tool in WispTool.allCases {
            #expect(!tool.title.isEmpty && !tool.subtitle.isEmpty && !tool.symbol.isEmpty)
            #expect(!tool.keywords.isEmpty)
            #expect(tool.keywords.allSatisfy { $0 == $0.lowercased() })
            #expect(tool.title.first?.isUppercase == true)
        }
    }

    @Test func studyToolsNeedTheAssistantWhereTheirFeatureDoes() {
        #expect(WispTool.quizMe.requiredFeatures == [.quiz, .assistant])
        #expect(WispTool.lectureNotes.requiredFeatures == [.lectureMode])
        #expect(WispTool.history.requiredFeatures.isEmpty)
        #expect(!WispTool.quizMe.isAvailable(enabledFeatures: [.quiz]))
        #expect(WispTool.quizMe.isAvailable(enabledFeatures: [.quiz, .assistant]))
    }
}

// MARK: - Search

@Suite struct ToolSearchTests {
    @Test func titlePrefixWinsOverKeywords() {
        let results = ToolSearch.matches("quiz")
        #expect(results.first == .quizMe)
    }

    @Test func studentWordsFindTools() {
        #expect(ToolSearch.matches("pomodoro").first == .studySession)
        #expect(ToolSearch.matches("flashcards").prefix(2).contains(.reviewCards))
        #expect(ToolSearch.matches("side by side").first == .splitView)
        #expect(ToolSearch.matches("lecture").first == .lectureNotes)
        #expect(ToolSearch.matches("ram").first == .activityMonitor)
    }

    @Test func wordPrefixInTitle() {
        #expect(ToolSearch.matches("mixer").first == .soundMixer)
        #expect(ToolSearch.matches("study ses").first == .studySession)
    }

    @Test func caseAndDiacriticsDontMatter() {
        #expect(ToolSearch.matches("RÉADER").first == .reader)
    }

    @Test func fuzzySubsequenceOnTitle() {
        #expect(ToolSearch.matches("rdr").contains(.reader))
        #expect(ToolSearch.matches("zzq").isEmpty)
    }

    @Test func oneLetterPlainQueriesStayQuiet() {
        #expect(ToolSearch.matches("r").isEmpty)
        #expect(ToolSearch.matches("").isEmpty)
        #expect(ToolSearch.matches("   ").isEmpty)
    }

    @Test func urlsAndSearchesDontMatch() {
        #expect(ToolSearch.matches("github.com/apple").isEmpty)
        #expect(ToolSearch.matches("best pizza near me").isEmpty)
    }

    @Test func slashListsEverythingByCategory() {
        #expect(ToolSearch.isToolQuery("/"))
        #expect(ToolSearch.isToolQuery(" > quiz"))
        #expect(!ToolSearch.isToolQuery("quiz"))
        #expect(ToolSearch.toolQuery("/ quiz") == "quiz")
        #expect(ToolSearch.toolQuery("quiz") == nil)
        let all = ToolSearch.matches("/", limit: 100)
        #expect(all.count == WispTool.allCases.count)
        #expect(all.first?.category == .study)
        #expect(all.last?.category == .browser)
        // Categories are contiguous and in order.
        let order = all.map { WispToolCategory.allCases.firstIndex(of: $0.category)! }
        #expect(order == order.sorted())
    }

    @Test func slashAllowsOneLetter() {
        #expect(!ToolSearch.matches("/r").isEmpty)
        #expect(ToolSearch.matches(">quiz").first == .quizMe)
    }

    @Test func limitAndStableOrder() {
        #expect(ToolSearch.matches("/", limit: 3).count == 3)
        #expect(ToolSearch.matches("/", limit: 0).isEmpty)
        #expect(ToolSearch.matches("tab") == ToolSearch.matches("tab"))
        // Restricting the tool list restricts results.
        #expect(ToolSearch.matches("quiz", in: [.reader]).isEmpty)
    }
}

// MARK: - Suggestions

@Suite struct ToolSuggesterTests {
    private let lecture = PageFacts(url: url("https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
                                    title: "Lecture 12: The Krebs cycle", isVideo: true)

    @Test func lectureOnYouTube() {
        let suggestion = ToolSuggester.suggestion(for: lecture, state: DiscoveryState(), enabled: allOn, now: now, calendar: utc)
        #expect(suggestion?.tool == .lectureNotes)
        #expect(suggestion?.id == "suggest.lectureNotes")
    }

    @Test func plainVideoIsNotALecture() {
        let music = PageFacts(url: url("https://www.youtube.com/watch?v=dQw4w9WgXcQ"), title: "Never Gonna Give You Up",
                              isVideo: true)
        #expect(ToolSuggester.suggestion(for: music, state: DiscoveryState(), enabled: allOn, now: now) == nil)
    }

    @Test func courseSiteVideoIsALecture() {
        let khan = PageFacts(url: url("https://www.khanacademy.org/science/biology/v/krebs"), title: "Krebs", isVideo: true)
        #expect(khan.isLecture)
        let vimeo = PageFacts(url: url("https://vimeo.com/123456789"), title: "Intro to Linear Algebra")
        #expect(vimeo.isLecture)
        let notVideo = PageFacts(url: url("https://www.coursera.org/learn/ml"), title: "Machine learning course")
        #expect(!notVideo.isLecture)
    }

    @Test func articleOnLearningSiteSuggestsQuizFirst() {
        let wiki = PageFacts(url: url("https://en.wikipedia.org/wiki/Cellular_respiration"), title: "Cellular respiration",
                             isArticle: true)
        #expect(ToolSuggester.suggestion(for: wiki, state: DiscoveryState(), enabled: allOn, now: now)?.tool == .quizMe)
        let edu = PageFacts(url: url("https://chem.example.edu/notes/acids"), isArticle: true)
        #expect(ToolSuggester.suggestion(for: edu, state: DiscoveryState(), enabled: allOn, now: now)?.tool == .quizMe)
    }

    @Test func articleElsewhereSuggestsReader() {
        let blog = PageFacts(url: url("https://blog.example.com/long-post"), isArticle: true)
        #expect(ToolSuggester.suggestion(for: blog, state: DiscoveryState(), enabled: allOn, now: now)?.tool == .reader)
    }

    @Test func quizFallsBackToReaderWhenOff() {
        let wiki = PageFacts(url: url("https://en.wikipedia.org/wiki/Mitosis"), isArticle: true)
        let suggestion = ToolSuggester.suggestion(for: wiki, state: DiscoveryState(), enabled: { $0 != .quizMe }, now: now)
        #expect(suggestion?.tool == .reader)
    }

    @Test func productTabsSuggestCompare() {
        let tabs = [url("https://www.amazon.com/dp/B0A1"), url("https://www.amazon.com/dp/B0A2"),
                    url("https://www.bestbuy.com/site/headphones/123.p"), url("https://en.wikipedia.org/wiki/Headphones")]
        let facts = PageFacts(url: tabs[0], title: "Headphones", openTabURLs: tabs)
        #expect(facts.productTabCount == 3)
        #expect(ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: allOn, now: now)?.tool == .compareTabs)
        // Not while on the Wikipedia tab, and not with only two product tabs.
        let onWiki = PageFacts(url: tabs[3], openTabURLs: tabs)
        #expect(ToolSuggester.suggestion(for: onWiki, state: DiscoveryState(), enabled: allOn, now: now)?.tool != .compareTabs)
        let two = PageFacts(url: tabs[0], openTabURLs: Array(tabs.prefix(2)))
        #expect(ToolSuggester.suggestion(for: two, state: DiscoveryState(), enabled: allOn, now: now) == nil)
    }

    @Test func storeSearchPagesArentProducts() {
        #expect(!ToolSuggester.looksLikeProduct(url("https://www.amazon.com/s?k=headphones")))
        #expect(ToolSuggester.looksLikeProduct(url("https://shop.example.com/products/blue-mug")))
        #expect(!ToolSuggester.looksLikeProduct(url("https://example.com/about")))
    }

    @Test func neverForToolsAlreadyUsed() {
        var state = DiscoveryState()
        state.markUsed(.lectureNotes)
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: now) == nil)
    }

    @Test func neverAfterDismissedForGood() {
        var state = DiscoveryState()
        state.dismiss("suggest.lectureNotes")
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: now) == nil)
    }

    @Test func coolDownOfThirtyMinutes() {
        var state = DiscoveryState()
        state.markShown("suggest.lectureNotes", at: now, calendar: utc)
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: now + 29 * 60, calendar: utc) == nil)
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: now + 31 * 60, calendar: utc) != nil)
    }

    @Test func threeADay() {
        var state = DiscoveryState()
        for tool in ["reader", "quizMe", "compareTabs"] { state.markShown("suggest." + tool, at: now, calendar: utc) }
        #expect(state.suggestionsShown(on: now, calendar: utc) == 3)
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: now + 60, calendar: utc) == nil)
        let tomorrow = now + 24 * 3600
        #expect(state.suggestionsShown(on: tomorrow, calendar: utc) == 0)
        #expect(ToolSuggester.suggestion(for: lecture, state: state, enabled: allOn, now: tomorrow, calendar: utc) != nil)
    }

    @Test func hintsDontCountTowardTheDailyCap() {
        var state = DiscoveryState()
        state.markShown("hint.peek", at: now, calendar: utc)
        #expect(state.suggestionsShown(on: now, calendar: utc) == 0)
    }

    @Test func disabledFeatureNeverSuggested() {
        let suggestion = ToolSuggester.suggestion(for: lecture, state: DiscoveryState(), enabled: { $0 != .lectureNotes }, now: now)
        #expect(suggestion == nil)
    }

    @Test func onlyWebPages() {
        let local = PageFacts(url: url("file:///Users/me/lecture.html"), title: "Lecture 1", isArticle: true, isVideo: true)
        #expect(ToolSuggester.suggestion(for: local, state: DiscoveryState(), enabled: allOn, now: now) == nil)
        #expect(ToolSuggester.suggestion(for: PageFacts(url: nil), state: DiscoveryState(), enabled: allOn, now: now) == nil)
    }

    @Test func tidyIsLeftToTidyNudge() {
        let many = (0..<30).map { url("https://example.com/\($0)") }
        let facts = PageFacts(url: many[0], openTabURLs: many)
        #expect(ToolSuggester.suggestion(for: facts, state: DiscoveryState(), enabled: allOn, now: now) == nil)
    }
}

// MARK: - Hints

@Suite struct FirstUseHintTests {
    @Test func firstLaunchOnStartPageTeachesSlash() {
        let context = HintContext(launches: 1, isOnStartPage: true)
        #expect(FirstUseHint.next(state: DiscoveryState(), context: context, now: now, calendar: utc) == .commandBarTools)
    }

    @Test func nothingOnAPlainPageOnFirstLaunch() {
        let context = HintContext(launches: 1, openTabs: 6, isOnWebPage: true, isOnArticle: true)
        #expect(FirstUseHint.next(state: DiscoveryState(), context: context, now: now, calendar: utc) == nil)
    }

    @Test func oneNewHintADay() {
        var state = DiscoveryState()
        state.markShown(FirstUseHint.commandBarTools.id, at: now, calendar: utc)
        state.dismiss(FirstUseHint.commandBarTools.id)
        let context = HintContext(launches: 2, isOnStartPage: true)
        #expect(FirstUseHint.next(state: state, context: context, now: now + 60, calendar: utc) == nil)
        #expect(FirstUseHint.next(state: state, context: context, now: now + 86_400, calendar: utc) == .studySession)
    }

    @Test func hintShownTodayKeepsShowingUntilDismissed() {
        var state = DiscoveryState()
        state.markShown(FirstUseHint.commandBarTools.id, at: now, calendar: utc)
        let context = HintContext(launches: 2, isOnStartPage: true)
        #expect(FirstUseHint.next(state: state, context: context, now: now + 60, calendar: utc) == .commandBarTools)
    }

    @Test func usingTheToolRetiresTheHint() {
        var state = DiscoveryState()
        state.dismiss(FirstUseHint.commandBarTools.id)
        state.markUsed(.studySession)
        let context = HintContext(launches: 3, isOnStartPage: true)
        #expect(FirstUseHint.next(state: state, context: context, now: now, calendar: utc) == nil)
    }

    @Test func contextPicksTheRightHint() {
        let article = HintContext(launches: 2, openTabs: 2, isOnWebPage: true, isOnArticle: true)
        #expect(FirstUseHint.next(state: DiscoveryState(), context: article, now: now, calendar: utc) == .explainSimply)
        let busy = HintContext(launches: 2, openTabs: 5, isOnWebPage: true)
        #expect(FirstUseHint.next(state: DiscoveryState(), context: busy, now: now, calendar: utc) == .splitView)
        var state = DiscoveryState()
        state.markUsed(.splitView)
        let crowded = HintContext(launches: 3, openTabs: 9, spaceCount: 1, isOnWebPage: true)
        #expect(FirstUseHint.next(state: state, context: crowded, now: now, calendar: utc) == .spaces)
    }

    @Test func featureOffSkipsHint() {
        let article = HintContext(launches: 2, isOnWebPage: true, isOnArticle: true,
                                  enabledFeatures: Set(BrowserFeature.allCases).subtracting([.assistant]))
        #expect(FirstUseHint.next(state: DiscoveryState(), context: article, now: now, calendar: utc) != .explainSimply)
    }

    @Test func idsAreDistinct() {
        let ids = FirstUseHint.allCases.map(\.id) + WispTool.allCases.map(ToolSuggestion.id(for:))
        #expect(Set(ids).count == ids.count)
    }
}

// MARK: - State

@Suite struct DiscoveryStateTests {
    @Test func roundTrips() throws {
        var state = DiscoveryState()
        state.markUsed(.reader)
        state.dismiss("hint.peek")
        state.markShown("suggest.quizMe", at: now, calendar: utc)
        state.markLaunch(at: now)
        let data = try JSONEncoder().encode(state)
        #expect(try JSONDecoder().decode(DiscoveryState.self, from: data) == state)
    }

    @Test func lossyDecodingSkipsUnknownTools() throws {
        let json = #"{"used":["reader","hologram"],"dismissed":["hint.peek"],"launches":"lots"}"#
        let state = try JSONDecoder().decode(DiscoveryState.self, from: Data(json.utf8))
        #expect(state.used == [.reader])
        #expect(state.dismissed == ["hint.peek"])
        #expect(state.launches == 0)
        let empty = try JSONDecoder().decode(DiscoveryState.self, from: Data("{}".utf8))
        #expect(empty == DiscoveryState())
    }

    @Test func launchesAndDays() {
        var state = DiscoveryState()
        #expect(state.daysSinceFirstLaunch(at: now, calendar: utc) == 0)
        state.markLaunch(at: now)
        state.markLaunch(at: now + 3 * 86_400)
        #expect(state.launches == 2)
        #expect(state.firstLaunch == now)
        #expect(state.daysSinceFirstLaunch(at: now + 3 * 86_400, calendar: utc) == 3)
    }
}
