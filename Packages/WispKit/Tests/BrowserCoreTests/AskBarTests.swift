import BrowserCore
import Foundation
import Testing

@Suite("Ask in the bar")
struct AskBarTests {
    private let search = CommandSuggestion.search(query: "cats", engine: .google)
    private let suggestion = CommandSuggestion.searchSuggestion(query: "cats facts", engine: .google)

    @Test func addsAnAskRowAfterTheOthers() {
        let rows = AskBarRows.rows([search, suggestion], for: "cats", followingUp: false)
        #expect(rows == [search, suggestion, .ask(question: "cats")])
    }

    @Test func followUpsAskFirst() {
        let rows = AskBarRows.rows([search, .ask(question: "old"), suggestion], for: "and dogs?", followingUp: true)
        #expect(rows == [.ask(question: "and dogs?"), search, suggestion])
    }

    @Test func questionMarkIsDroppedFromTheQuestion() {
        let rows = AskBarRows.rows([], for: "? why is the sky blue", followingUp: false)
        #expect(rows == [.ask(question: "why is the sky blue")])
    }

    @Test func leavesAnExistingAskRowAlone() {
        let existing: [CommandSuggestion] = [.ask(question: "why"), search]
        #expect(AskBarRows.rows(existing, for: "?why", followingUp: false) == existing)
    }

    @Test func skipsAddressesToolsAndEmptyText() {
        let open = CommandSuggestion.open(URL(string: "https://apple.com")!)
        #expect(AskBarRows.rows([open], for: "apple.com", followingUp: false) == [open])
        #expect(AskBarRows.rows([search], for: "/quiz", followingUp: false) == [search])
        #expect(AskBarRows.rows([], for: "   ", followingUp: true) == [])
        #expect(AskBarRows.rows([], for: "?", followingUp: false) == [])
    }

    @Test func staysWithinTheLimit() {
        let many = (0..<12).map { CommandSuggestion.searchSuggestion(query: "q\($0)", engine: .google) }
        let rows = AskBarRows.rows(many, for: "q", followingUp: false)
        #expect(rows.count == 9)
        #expect(rows.last == .ask(question: "q"))
        let followUp = AskBarRows.rows(many, for: "q", followingUp: true)
        #expect(followUp.count == 9)
        #expect(followUp.first == .ask(question: "q"))
    }

    @Test func isOffUntilChosenAndNeedsTheAssistant() {
        let feature = BrowserFeature.askBar
        #expect(feature.isOptIn)
        #expect(feature.requirements == [.assistant])
        #expect(!BrowserSettings().isEnabled(feature))
        #expect(ModToolGroup.productivity.features.contains(feature))
    }

    @Test func promptsSayTheBarAnswers() {
        let lines = CommandBarPrompts.prompts(bangs: false, asks: true, asksInBar: true)
        #expect(lines.first == "Search or ask anything")
        #expect(!lines.contains { $0.contains("Start with ?") })
    }
}
