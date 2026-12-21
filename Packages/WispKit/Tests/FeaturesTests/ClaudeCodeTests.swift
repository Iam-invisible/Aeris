import BrowserCore
import Foundation
import Testing
@testable import Assistant

/// Running Claude Code, with small scripts in its place: no account, no network, nobody's plan used.
@Suite("Claude Code")
struct ClaudeCodeTests {
    private func script(_ body: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ClaudeCodeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "claude")
        try Data("#!/bin/bash\n\(body)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func answer(_ url: URL?, to message: String = "Hi") async throws -> [String] {
        var texts: [String] = []
        for try await text in ClaudeCode.answer(to: message, executable: url) { texts.append(text) }
        return texts
    }

    @Test func readsTheAnswer() async throws {
        let url = try script("""
            cat > /dev/null
            echo '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hel"}}}'
            echo '{"type":"stream_event","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"lo"}}}'
            echo '{"type":"result","subtype":"success","is_error":false,"result":"Hello"}'
            """)
        #expect(try await answer(url).last == "Hello")
    }

    /// More than a pipe holds at once, counted by the script: it must all arrive, without a deadlock.
    @Test func sendsLongPages() async throws {
        let url = try script(#"n=$(wc -c | tr -d ' '); echo "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"$n\"}""#)
        #expect(try await answer(url, to: String(repeating: "x", count: 300_000)).last == "300000")
    }

    /// It never reads the question, which would end Wisp with SIGPIPE if that weren't switched off.
    @Test func survivesAnEarlyExit() async throws {
        let url = try script("exit 1")
        await #expect(throws: ClaudeFailure.other) { try await answer(url, to: String(repeating: "x", count: 300_000)) }
    }

    @Test func missingClaudeCode() async {
        await #expect(throws: ClaudeFailure.notInstalled) { try await answer(nil) }
        #expect(ClaudeCode.executable(in: ["/nowhere/claude"]) == nil)
    }

    @Test func stoppingEndsTheProcess() async throws {
        let marker = FileManager.default.temporaryDirectory.appending(path: "claude-pid-\(UUID().uuidString)")
        let url = try script("echo $$ > '\(marker.path)'; exec sleep 60")
        let task = Task { try await answer(url) }
        var pid: pid_t = 0
        for _ in 0..<200 where pid == 0 {
            try await Task.sleep(for: .milliseconds(20))
            pid = (try? String(contentsOf: marker, encoding: .utf8)).flatMap { pid_t($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
        }
        try #require(pid > 0)
        task.cancel()
        for _ in 0..<200 where kill(pid, 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(kill(pid, 0) != 0)
    }

    @Test func usesThePlanNotAnAPIKey() {
        let result = ClaudeCode.environment(for: URL(filePath: "/x/bin/claude"), from: ["HOME": "/h", "ANTHROPIC_API_KEY": "k", "ANTHROPIC_AUTH_TOKEN": "t"])
        #expect(result["HOME"] == "/h")
        #expect(result["PATH"]?.hasPrefix("/x/bin:") == true)
        #expect(result.keys.allSatisfy { !$0.hasPrefix("ANTHROPIC") })
    }

    /// Arguments are visible to other apps on the Mac, so the page and the question must not be in them.
    @Test func runsWithoutToolsOrPrivateWordsInItsArguments() {
        let arguments = ClaudeCode.arguments
        #expect(arguments[arguments.firstIndex(of: "--tools")! + 1] == "")
        #expect(arguments.contains("--no-session-persistence"))
        #expect(arguments.last == ClaudePrompt.instructions)
    }

    @MainActor @Test func pickingAnotherEngineStartsANewChat() {
        let page = PageText(title: "Page", url: nil, text: "Text")
        let chat = AssistantChat(page: page)
        var engine = ChatEngine.appleIntelligence
        chat.engine = { engine }
        chat.send("what do you know about me") // answered without a model
        #expect(!chat.messages.isEmpty)
        engine = .claude
        chat.followEngine()
        #expect(chat.messages.isEmpty)
        #expect(chat.page == page)
    }
}
