import Foundation
import Testing
@testable import BrowserCore

@Suite("Assistant memory")
struct AssistantMemoryTests {
    // MARK: The chat so far

    @Test func recapKeepsTheNewestTurnsThatFit() {
        let turns: [ConversationRecap.Turn] = [
            .init(.user, "What's a good first language to learn?"),
            .init(.assistant, String(repeating: "Python is friendly. ", count: 60)),
            .init(.action, "Close 2 tabs — done"),
            .init(.user, ""),
            .init(.user, "And after that?"),
        ]
        let all = ConversationRecap.text(turns, maxCharacters: 4_000)
        let lines = all.split(separator: "\n")
        #expect(lines.count == 4)
        #expect(lines.first == "User: What's a good first language to learn?")
        #expect(lines[1].count <= "Assistant: ".count + ConversationRecap.maxTurnCharacters)
        #expect(lines[2] == "Planned in the browser: Close 2 tabs — done")
        let short = ConversationRecap.text(turns, maxCharacters: 120)
        #expect(short.hasSuffix("User: And after that?"))
        #expect(!short.contains("first language"))
        #expect(short.count <= 120)
    }

    @Test func plansBecomeOneLine() {
        let tab = ActionContext.Tab(id: UUID(), title: "Lo-fi beats", url: URL(string: "https://www.youtube.com/watch?v=1"))
        var builder = ActionPlanBuilder(context: ActionContext(tabs: [tab], spaces: [], currentSpaceID: nil))
        _ = builder.tabs(.close, TabSelector(matching: "youtube"))
        var run = ActionRun(plan: builder.plan)
        #expect(ConversationRecap.line(for: run) == "Close “Lo-fi beats” (Lo-fi beats) — waiting for the user to run it")
        run.start()
        if let step = run.next() { run.record(step, .done, undo: [.setMuted([tab.id], false)]) }
        _ = run.next()
        #expect(ConversationRecap.line(for: run).hasSuffix("— done"))
        _ = run.takeUndo()
        #expect(ConversationRecap.line(for: run).hasSuffix("— undone"))
    }

    @Test func instructionsCarryTheUserAndTheRecap() {
        let plain = AssistantPrompts.chatInstructions(page: nil, aboutUser: nil, recap: nil)
        #expect(plain == AssistantPrompts.generalInstructions)
        let full = AssistantPrompts.chatInstructions(page: nil, aboutUser: "- The user is a nurse", recap: "User: hi")
        #expect(full.contains("- The user is a nurse"))
        #expect(full.hasSuffix("The conversation so far, oldest first:\nUser: hi"))
        #expect(AssistantPrompts.catchingUp("why?", since: "") == "why?")
        #expect(AssistantPrompts.catchingUp("what did you close?", since: "Done in the browser: Close 2 tabs")
            .hasSuffix("The user now says: what did you close?"))
    }

    // MARK: Wording

    @Test func factsAreWrittenToTheUserAndReadAboutThem() {
        #expect(MemoryText.secondPerson("I'm a nurse and my cat is Bo.") == "You're a nurse and your cat is Bo.")
        #expect(MemoryText.secondPerson("I am in year 2, it suits me") == "You are in year 2, it suits you")
        #expect(MemoryText.secondPerson("You like jazz") == "You like jazz")
        #expect(MemoryText.thirdPerson("You're studying biology") == "The user is studying biology")
        #expect(MemoryText.thirdPerson("Your exam is in May, you said") == "The user's exam is in May, the user said")
        #expect(MemoryText.tidied("  “i'm learning Swift.” ") == "You're learning Swift")
        #expect(MemoryText.tidied("hi") == nil)
        #expect(MemoryText.tidied("Am I right?") == nil)
    }

    @Test func privateThingsAreNeverKept() {
        #expect(MemoryText.tidied("I was diagnosed with diabetes") == nil)
        #expect(MemoryText.tidied("my email is someone@example.com") == nil)
        #expect(MemoryText.tidied("my number is 555 123 4567") == nil)
        #expect(MemoryText.tidied("I'm a Republican") == nil)
        #expect(MemoryText.tidied("my salary is fine") == nil)
        #expect(MemoryText.tidied("I'm in year 12") == "You're in year 12")
        #expect(MemoryText.tidied("I work at a bank") == "You work at a bank")
    }

    // MARK: Keeping facts

    @Test func addsReplacesAndForgets() {
        var memory = AssistantMemory()
        #expect(memory.add("I'm studying biology", source: .told)?.text == "You're studying biology")
        memory.add("I like short answers", source: .learned)
        memory.add("I'm studying biology.", source: .learned) // the same thing again replaces it
        #expect(memory.facts.map(\.text) == ["You like short answers", "You're studying biology"])
        memory.add("I'm studying chemistry", source: .told) // a different subject is a new fact
        #expect(memory.facts.count == 3)
        #expect(memory.add("my password is hunter2", source: .told) == nil)
        #expect(memory.forget(matching: "that I'm studying biology").map(\.text) == ["You're studying biology"])
        #expect(memory.forget(matching: "something unrelated").isEmpty)
        #expect(memory.facts.count == 2)
        memory.removeAll()
        #expect(memory.facts.isEmpty)
    }

    @Test func keepsAtMostTheLimitAndPromptsNewestFirst() {
        var memory = AssistantMemory()
        for index in 0..<(AssistantMemory.maxFacts + 5) { memory.add("You collect stamps\(index)", source: .learned) }
        #expect(memory.facts.count == AssistantMemory.maxFacts)
        #expect(memory.facts.first?.text == "You collect stamps5")
        let block = memory.promptBlock(maxCharacters: 200) ?? ""
        #expect(block.hasPrefix("- The user collect stamps\(AssistantMemory.maxFacts + 4)\n"))
        #expect(block.count <= 200)
        #expect(AssistantMemory().promptBlock() == nil)
    }

    @Test func savesAndLoads() throws {
        var memory = AssistantMemory()
        memory.add("I'm learning Spanish", source: .told)
        let data = try JSONEncoder().encode(memory)
        #expect(try JSONDecoder().decode(AssistantMemory.self, from: data) == memory)
    }

    // MARK: Commands

    @Test func understandsRememberAndForget() {
        #expect(MemoryCommand.parse("Remember that I'm a Nurse.") == .remember("I'm a Nurse"))
        #expect(MemoryCommand.parse("please remember my exam is on May 3") == .remember("my exam is on May 3"))
        #expect(MemoryCommand.parse("Can you remember: answers in French") == .remember("answers in French"))
        #expect(MemoryCommand.parse("remember when we went there") == nil)
        #expect(MemoryCommand.parse("Do you remember the capital of France?") == nil)
        #expect(MemoryCommand.parse("forget that I'm a nurse") == .forget("I'm a nurse"))
        #expect(MemoryCommand.parse("Forget everything!") == .forgetAll)
        #expect(MemoryCommand.parse("forget it") == nil)
        #expect(MemoryCommand.parse("What do you know about me?") == .list)
        #expect(MemoryCommand.parse("what is a mitochondrion") == nil)
    }

    @Test func onlyMessagesAboutThemselvesAreLearnedFrom() {
        #expect(MemoryLearning.mightMentionSelf("I'm a beginner, how do loops work?"))
        #expect(MemoryLearning.mightMentionSelf("My teacher wants 500 words"))
        #expect(!MemoryLearning.mightMentionSelf("How do bridges work?"))
        #expect(!MemoryLearning.mightMentionSelf("remember that I'm a nurse")) // handled as a command
        #expect(!MemoryLearning.mightMentionSelf("I see"))
    }

    @Test func learnedFactsMustBeSaidInTheMessage() {
        let nursing = "I'm a second year nursing student, how does the heart pump blood?"
        #expect(MemoryLearning.accepts("You're a second year nursing student", from: nursing))
        #expect(MemoryLearning.accepts("You use a MacBook Air.", from: "I use a MacBook Air. How do I make a list?"))
        #expect(!MemoryLearning.accepts("You want to make a list.", from: "I use a MacBook Air. How do I make a list?"))
        // Seen from the real model: invented facts that copy the prompt's shape.
        #expect(!MemoryLearning.accepts("You're studying chemistry in year 3.", from: "My exam is tomorrow, what is osmosis?"))
        #expect(!MemoryLearning.accepts("You use Python and JavaScript.", from: "I prefer short answers. What is recursion?"))
        #expect(MemoryLearning.accepts("You prefer short answers", from: "I prefer short answers. What is recursion?"))
        #expect(!MemoryLearning.accepts("Your exam is tomorrow", from: "My exam is tomorrow, what is osmosis?"))
        #expect(!MemoryLearning.accepts("The user is a nurse", from: "I'm a nurse"))
        #expect(!MemoryLearning.mightMentionSelf("I have anxiety, any tips for exams?"))
    }

    @Test func memoryIsOffUntilChosen() {
        #expect(AssistantModes()[.memory] == .off)
        #expect(AssistantTool.memory.supportedModes == AssistantMode.allCases)
    }
}
