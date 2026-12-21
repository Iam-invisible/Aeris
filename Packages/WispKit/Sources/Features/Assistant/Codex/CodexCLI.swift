import BrowserCore
import Foundation

/// ChatGPT through the installed Codex CLI. Each question runs in a fresh empty folder, with no idle helper.
/// Codex handles authentication. Check the sign-in method before providing any page text to the CLI.
public enum CodexCLI {
    static func executable(home: String = NSHomeDirectory()) -> URL? {
        let places = ["\(home)/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex",
                      "\(home)/.npm-global/bin/codex", "\(home)/.bun/bin/codex",
                      "\(home)/.codex/packages/standalone/current/bin/codex", "/Applications/Codex.app/Contents/Resources/codex"]
        return places.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(filePath: $0) }
    }

    public static var isInstalled: Bool { executable() != nil }

    static func environment(for executable: URL, from own: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var result = own.filter { ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "CODEX_HOME"].contains($0.key) }
        result["HOME"] = result["HOME"] ?? NSHomeDirectory()
        result["PATH"] = [executable.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin",
                          "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
        return result
    }

    // Only fixed instructions go in the arguments. Ignore the user's coding setup, including configured MCP servers.
    static let arguments = [
        "exec", "--json", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config", "--ignore-rules",
        "--sandbox", "read-only", "-c", "approval_policy=\"never\"", "-c", "web_search=\"disabled\"",
        "-c", "project_doc_max_bytes=0", "-c", "history.persistence=\"none\"", "-c", "model_reasoning_effort=\"low\"",
        "-c", "developer_instructions=\"\(RemoteChatPrompt.instructions) Do not use tools or inspect files.\""
    ] + ["shell_tool", "shell_snapshot", "view_image", "image_generation", "apps", "plugins", "hooks", "memories",
         "browser_use", "computer_use", "multi_agent", "skill_search"].flatMap { ["-c", "features.\($0)=false"] } + ["-"]

    static func answer(to message: String, executable: URL? = executable()) async throws -> String {
        guard let executable else { throw CodexFailure.notInstalled }
        let folder = FileManager.default.temporaryDirectory.appending(path: "Wisp-Codex-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }

        // An API key can also be saved in Codex itself. Don't use it, change it, or log the user out.
        let login = try await run(executable, in: folder, arguments: ["login", "status"], input: nil)
        guard login.status == 0,
              String(decoding: login.data, as: UTF8.self).split(whereSeparator: \.isNewline).contains("Logged in using ChatGPT")
        else { throw CodexFailure.signedOut }

        let reply = try await run(executable, in: folder, arguments: arguments, input: message)
        return try CodexReply.answer(from: reply.data, exitCode: reply.status)
    }

    private static func run(_ executable: URL, in folder: URL, arguments: [String], input: String?) async throws
        -> (data: Data, status: Int32) {
        try Task.checkCancellation()
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.environment = environment(for: executable)
        let output = Pipe(), pipe = Pipe()
        process.standardOutput = output
        // Login status is printed on stderr. Never mix diagnostics into the JSON response.
        if input == nil { process.standardError = output } else { process.standardError = FileHandle.nullDevice }
        process.standardInput = pipe
        let writer = pipe.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        // Register before launch. A short-lived CLI can exit before the reader reaches waitUntilExit(),
        // which can leave Foundation spinning a worker's run loop indefinitely.
        let exited = DispatchGroup()
        exited.enter()
        process.terminationHandler = { _ in exited.leave() }
        do { try process.run() } catch {
            exited.leave()
            throw CodexFailure.other
        }
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // Large pages can fill the pipe. Drain output independently and keep both waits off Swift's executor.
                DispatchQueue.global(qos: .userInitiated).async {
                    if let input { try? writer.write(contentsOf: Data(input.utf8)) }
                    try? writer.close()
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    exited.notify(queue: .global(qos: .userInitiated)) {
                        continuation.resume(returning: (data, process.terminationStatus))
                    }
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        return result
    }
}
