import BrowserCore
import Foundation
import Testing

@Suite("ChatGPT replies")
struct CodexReplyTests {
    @Test func readsOnlyTheLastAnswerOfACompletedTurn() throws {
        let output = Data("""
            {"type":"error","message":"reconnecting"}
            {"type":"item.completed","item":{"type":"agent_message","text":"First thought"}}
            {"type":"item.completed","item":{"type":"agent_message","text":"A kite\\n🪁"}}
            {"type":"item.completed","item":{"type":"reasoning","text":"hidden"}}
            {"type":"item.completed","item":{"type":"agent_message","phase":"commentary","text":"working"}}
            {"type":"turn.completed"}
            """.utf8)
        #expect(try CodexReply.answer(from: output, exitCode: 0) == "A kite\n🪁")
    }

    @Test func rejectsIncompleteOrFailedReplies() {
        let answer = #"{"type":"item.completed","item":{"type":"agent_message","text":"draft"}}"#
        let end = #"{"type":"turn.completed"}"#
        for (output, code) in [(answer, 0), (end, 0), ("bad output", 0), (answer + "\n" + end, 1)] {
            #expect(throws: CodexFailure.other) { try CodexReply.answer(from: Data(output.utf8), exitCode: Int32(code)) }
        }
    }

    @Test func reportsFailuresWithoutReturningDiagnostics() {
        for (message, failure) in [("401 Unauthorized", CodexFailure.signedOut), ("usage limit", .limitReached),
                                   ("Network unreachable", .offline), ("unknown", .other)] {
            let output = #"{"type":"turn.failed","error":{"message":"\#(message)"}}"#
            #expect(throws: failure) { try CodexReply.answer(from: Data(output.utf8), exitCode: 1) }
        }
    }

    @Test func chatGPTIsOptInAndPersists() throws {
        var settings = BrowserSettings()
        #expect(settings.chatEngine == .appleIntelligence)
        #expect(ChatEngine.allCases.map(\.displayName) == ["Apple Intelligence", "Claude", "ChatGPT"])
        settings.chatEngine = .chatGPT
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: saved).chatEngine == .chatGPT)
        #expect(ChatEngine.chatGPT.footnote.contains("OpenAI"))
    }
}
