import Foundation
import Testing
@testable import BrowserCore

@Suite("Claude in the chat")
struct ClaudeChatTests {
    private func read(_ lines: String...) -> ClaudeStream {
        var stream = ClaudeStream()
        for line in lines { stream.read(Data(line.utf8)) }
        return stream
    }

    @Test func wordsArriveInPieces() {
        let stream = read(
            #"{"type":"system","subtype":"init","tools":[]}"#,
            #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"thinking_delta","thinking":"hm"}}}"#,
            #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi "}}}"#,
            "not json", "",
            #"{"type":"something_new","data":1}"#,
            #"{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"there"}}}"#)
        #expect(stream.text == "Hi there")
        #expect(!stream.isFinished)
    }

    @Test func theResultFillsInMissedPieces() {
        let stream = read(#"{"type":"result","subtype":"success","is_error":false,"stop_reason":"end_turn","result":"Hi there"}"#)
        #expect(stream.text == "Hi there")
        #expect(stream.isFinished)
        #expect(stream.failure == nil)
    }

    /// The real lines of a signed-out Claude Code 2.1.332: "success" with `is_error`.
    @Test func signedOut() {
        let stream = read(
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"Failed to authenticate: OAuth session expired"}]},"error":"authentication_failed"}"#,
            #"{"type":"result","subtype":"success","is_error":true,"stop_reason":"stop_sequence","result":"Failed to authenticate: OAuth session expired"}"#)
        #expect(stream.failure == .signedOut)
        #expect(stream.text.isEmpty)
    }

    @Test func aUsedUpPlanSaysWhenItResets() {
        let stream = read(#"{"type":"assistant","error":"rate_limit"}"#,
                          #"{"type":"result","subtype":"success","is_error":true,"result":"You've hit your limit · resets 3pm"}"#)
        #expect(stream.failure?.message == "You've hit your limit · resets 3pm")
    }

    @Test func refusalsAndUnknownErrors() {
        #expect(read(#"{"type":"result","subtype":"success","is_error":false,"stop_reason":"refusal","result":""}"#).failure == .declined)
        #expect(read(#"{"type":"result","subtype":"error_during_execution","is_error":true}"#).failure == .other)
    }

    @Test func theMessageHasThePageTheChatAndTheQuestion() {
        let page = PageText(title: "Bridge\nvote", url: URL(string: "https://me:pw@news.example/story?token=secret#top"), text: "They voted.")
        let text = ClaudePrompt.message("Why?", page: page, earlier: [.init(.user, "Who voted?"), .init(.assistant, "The council.")])
        #expect(text.contains("Title: Bridge vote"))
        #expect(text.contains("https://news.example/story\n"))
        #expect(!text.contains("secret") && !text.contains("pw"))
        #expect(text.contains("User: Who voted?\n\nYou: The council."))
        #expect(text.hasSuffix("<question>\nWhy?\n</question>"))
    }

    @Test func plansAndRememberedFactsStayOnTheMac() {
        let text = ClaudePrompt.message("Hi", page: nil, earlier: [.init(.action, "Close 1 tab (Secret plans)"), .init(.memory, "Is learning Spanish")])
        #expect(text == "<question>\nHi\n</question>")
    }

    @Test func longChatsKeepTheNewestTurns() {
        let long = String(repeating: "a", count: ClaudePrompt.conversationBudget)
        #expect(ClaudePrompt.conversation([.init(.user, long), .init(.assistant, "Newest")]) == "You: Newest")
    }

    @Test func claudeIsOnlyUsedOncePicked() throws {
        #expect(BrowserSettings().chatEngine == .appleIntelligence)
        var settings = BrowserSettings()
        settings.chatEngine = .claude
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings)).chatEngine == .claude)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).chatEngine == .appleIntelligence)
    }
}
