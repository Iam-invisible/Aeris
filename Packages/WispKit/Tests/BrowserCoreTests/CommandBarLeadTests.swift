import Foundation
import Testing
@testable import BrowserCore

struct CommandBarLeadTests {
    @Test func plainTextHasNoLead() {
        #expect(CommandBarLead.lead(for: "cats", bangs: [], asks: true) == .none)
        #expect(CommandBarLead.lead(for: "", bangs: [], asks: true) == .none)
        #expect(CommandBarLead.lead(for: "github.com", bangs: [], asks: true) == .none)
        #expect(CommandBarLead.none.label == nil)
    }

    @Test func slashAndChevronAreTools() {
        #expect(CommandBarLead.lead(for: "/", bangs: nil, asks: false) == .tools)
        #expect(CommandBarLead.lead(for: "  >quiz", bangs: nil, asks: false) == .tools)
        #expect(CommandBarLead.tools.label == "Tools")
    }

    @Test func questionMarkAsksOnlyWhenTheAssistantCan() {
        #expect(CommandBarLead.lead(for: "?why is the sky blue", bangs: nil, asks: true) == .ask)
        #expect(CommandBarLead.lead(for: "?why is the sky blue", bangs: nil, asks: false) == .none)
    }

    @Test func knownBangsLeadOnlyWithBangsOn() throws {
        let lead = CommandBarLead.lead(for: "!w cats", bangs: [], asks: false)
        guard case .bang(let bang) = lead else { Issue.record("expected a bang, got \(lead)"); return }
        #expect(bang.trigger == "w")
        #expect(lead.label == "Wikipedia")
        #expect(CommandBarLead.lead(for: "cats !w", bangs: [], asks: false) == lead)
        #expect(CommandBarLead.lead(for: "!w cats", bangs: nil, asks: false) == .none)
        #expect(CommandBarLead.lead(for: "!zzzz cats", bangs: [], asks: false) == .none)
    }

    @Test func promptsMentionOnlyWhatIsOn() {
        let all = CommandBarPrompts.prompts(bangs: true, asks: true)
        #expect(all.contains { $0.contains("!w") })
        #expect(all.contains { $0.contains("?") })
        let bare = CommandBarPrompts.prompts(bangs: false, asks: false)
        #expect(!bare.contains { $0.contains("!w") })
        #expect(!bare.contains { $0.contains("ask") })
        #expect(bare.first == "Search or enter an address")
    }

    @Test func promptsTakeTurnsFromTheFirst() {
        let lines = ["a", "b", "c"]
        let step = CommandBarPrompts.interval
        #expect(CommandBarPrompts.prompt(after: 0, in: lines) == "a")
        #expect(CommandBarPrompts.prompt(after: step * 0.99, in: lines) == "a")
        #expect(CommandBarPrompts.prompt(after: step, in: lines) == "b")
        #expect(CommandBarPrompts.prompt(after: step * 3.5, in: lines) == "a")
        #expect(CommandBarPrompts.prompt(after: -5, in: lines) == "a")
        #expect(CommandBarPrompts.prompt(after: 10, in: []) == "")
    }
}
