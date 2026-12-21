import Foundation
import Testing
@testable import BrowserCore

@Suite("Command bar ask row")
struct CommandSuggestionAskTests {
    private let window = UUID()

    private func rows(_ text: String, asks: Bool = true, detects: Bool = true, limit: Int = 9, bangs: [Bang]? = nil,
                      sources: CommandSuggestionSources = .init(openTabs: [])) -> [CommandSuggestion] {
        CommandSuggestionBuilder.suggestions(for: text, sources: sources, engine: .google, limit: limit, bangs: bangs,
                                             asks: asks, detectsQuestions: detects)
    }

    /// "When I ask": only a typed "?" asks; questions without it are plain searches.
    @Test func onRequestOnlyAsksWithAQuestionMarkPrefix() {
        #expect(!rows("what is the tallest mountain", detects: false).contains(.ask(question: "what is the tallest mountain")))
        #expect(rows("?what is the tallest mountain", detects: false).first == .ask(question: "what is the tallest mountain"))
    }

    @Test func questionDetection() {
        #expect(AskDetection.isQuestion("what is the tallest mountain"))
        #expect(AskDetection.isQuestion("How do magnets work"))
        #expect(AskDetection.isQuestion("best pizza near me?"))
        #expect(AskDetection.isQuestion("Explain quantum entanglement simply"))
        #expect(AskDetection.isQuestion("  compare iphone and pixel  "))
        #expect(AskDetection.isQuestion("is it going to rain"))
        #expect(!AskDetection.isQuestion("why not?"))                 // two words
        #expect(!AskDetection.isQuestion("best pizza near me"))       // no question mark or word
        #expect(!AskDetection.isQuestion("whatever happened to them")) // "whatever" isn't "what"
        #expect(!AskDetection.isQuestion("apple.com"))
        #expect(!AskDetection.isQuestion("https://example.com/what is this?"))
        #expect(!AskDetection.isQuestion(""))
    }

    @Test func questionMarkPrefixReplacesTheSearchRow() {
        let result = rows("? what is swift ", sources: .init(openTabs: [], searchSuggestions: ["what is swift ui"]))
        #expect(result.first == .ask(question: "what is swift"))
        #expect(result.first?.id == "ask:what is swift")
        #expect(!result.contains { if case .search = $0 { true } else { false } })
        #expect(result.filter { if case .ask = $0 { true } else { false } }.count == 1)
    }

    @Test func questionMarkPrefixOnAnAddress() {
        let result = rows("?apple.com")
        #expect(result == [.ask(question: "apple.com")])
    }

    @Test func loneQuestionMarkIsAPlainSearch() {
        #expect(rows("?") == [.search(query: "?", engine: .google)])
        #expect(rows("?   ") == [.search(query: "?", engine: .google)])
    }

    @Test func questionGetsAnAskRowAfterTheTopRow() {
        let result = rows("how do magnets work", sources: .init(openTabs: [], searchSuggestions: ["how do magnets work kids"]))
        #expect(result == [
            .search(query: "how do magnets work", engine: .google),
            .ask(question: "how do magnets work"),
            .searchSuggestion(query: "how do magnets work kids", engine: .google),
        ])
    }

    @Test func plainSearchesAndAddressesGetNoAskRow() {
        #expect(!rows("best pizza near me").contains { if case .ask = $0 { true } else { false } })
        #expect(rows("apple.com") == [.open(URL(string: "https://apple.com")!)])
    }

    @Test func offByDefault() {
        let sources = CommandSuggestionSources(openTabs: [])
        let off = CommandSuggestionBuilder.suggestions(for: "? how do magnets work", sources: sources, engine: .google)
        #expect(off == [.search(query: "? how do magnets work", engine: .google)])
        #expect(rows("how do magnets work", asks: false) == [.search(query: "how do magnets work", engine: .google)])
    }

    @Test func askRowCountsTowardTheLimit() {
        let sources = CommandSuggestionSources(openTabs: [], searchSuggestions: ["a", "b", "c", "d"])
        let result = rows("what is the time", limit: 3, sources: sources)
        #expect(result == [
            .search(query: "what is the time", engine: .google),
            .ask(question: "what is the time"),
            .searchSuggestion(query: "a", engine: .google),
        ])
        #expect(rows("what is the time", limit: 1, sources: sources) == [.search(query: "what is the time", engine: .google)])
    }

    @Test func bangSearchGetsNoAskRow() {
        let result = rows("!yt how do magnets work", bangs: [])
        #expect(!result.contains { if case .ask = $0 { true } else { false } })
        #expect(result.first.map { if case .bang = $0 { true } else { false } } == true)
    }

    @Test func emptyInputStillListsTabs() {
        let info = OpenTabInfo(windowID: window, tabID: UUID(), title: "Docs", url: URL(string: "https://example.com"))
        #expect(rows("", sources: .init(openTabs: [info])) == [.switchToTab(info)])
    }
}
