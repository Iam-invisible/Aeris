import BrowserCore
import Foundation
import Testing
@testable import Assistant

@Suite("ChatGPT through Codex")
struct CodexCLITests {
    private func withCLI(_ script: String, check: (URL) async throws -> Void) async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "test-codex-\(UUID().uuidString)")
        try Data("#!/bin/bash\n\(script)\n".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        try await check(url)
    }

    @Test func usesChatGPTAndPassesThePageOnlyOnStandardInput() async throws {
        try await withCLI("""
            if [[ "$*" == "login status" ]]; then echo 'Logged in using ChatGPT' >&2; exit 0; fi
            [[ "$1" == "exec" && "$*" != *private-page* ]] || exit 1
            [[ "$(wc -c | tr -d ' ')" == 300012 ]] || exit 2
            echo '{"type":"item.completed","item":{"type":"agent_message","text":"Ready"}}'
            echo '{"type":"turn.completed"}'
            """) { url in
            let message = "private-page" + String(repeating: "x", count: 300_000)
            let reply = try await CodexCLI.answer(to: message, executable: url)
            #expect(reply == "Ready")
        }
    }

    @Test func rejectsAPIKeyAndMissingClient() async throws {
        try await withCLI("""
            if [[ "$*" == "login status" ]]; then echo 'Logged in using an API key' >&2; exit 0; fi
            exit 1
            """) { url in
            await #expect(throws: CodexFailure.signedOut) { try await CodexCLI.answer(to: "Hi", executable: url) }
        }
        await #expect(throws: CodexFailure.notInstalled) { try await CodexCLI.answer(to: "Hi", executable: nil) }
    }

    @Test func stopEndsTheCLI() async throws {
        let marker = FileManager.default.temporaryDirectory.appending(path: "codex-test-pid-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: marker) }
        try await withCLI("""
            if [[ "$*" == "login status" ]]; then echo 'Logged in using ChatGPT' >&2; exit 0; fi
            echo $$ > '\(marker.path)'
            exec sleep 30
            """) { url in
            let request = Task { try await CodexCLI.answer(to: "Hi", executable: url) }
            defer { request.cancel() }
            for _ in 0..<200 where !FileManager.default.fileExists(atPath: marker.path) {
                try await Task.sleep(for: .milliseconds(20))
            }
            let pid = try #require(pid_t(String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
            request.cancel()
            await #expect(throws: CancellationError.self) { try await request.value }
            #expect(kill(pid, 0) != 0)
        }
    }

    @Test func isolatesChatFromCodingToolsAndKeys() {
        let environment = CodexCLI.environment(for: URL(filePath: "/bin/codex"), from: [
            "HOME": "/home", "OPENAI_API_KEY": "secret", "CODEX_API_KEY": "secret", "OPENAI_BASE_URL": "other"
        ])
        #expect(environment["HOME"] == "/home")
        #expect(environment.count == 2)
        for option in ["--ephemeral", "--ignore-user-config", "read-only", "features.hooks=false",
                       "features.apps=false", "features.shell_tool=false", "features.memories=false",
                       "features.plugins=false", "web_search=\"disabled\""] {
            #expect(CodexCLI.arguments.contains(option))
        }
    }

    @MainActor @Test func switchingCloudProvidersCancelsPendingWorkAndPreservesOnlyThePage() async {
        let page = PageText(title: "Test", url: nil, text: "Example")
        let chat = AssistantChat(page: page)
        chat.engine = { .chatGPT }
        chat.send("Pending question")
        chat.engine = { .claude }
        chat.followEngine()
        await Task.yield()
        #expect(!chat.isResponding)
        #expect(chat.messages.isEmpty)
        #expect(chat.page == page)
        chat.send("what do you know about me")
        #expect(!chat.messages.isEmpty)
        chat.engine = { .chatGPT }
        chat.followEngine()
        #expect(chat.messages.isEmpty)
    }
}
