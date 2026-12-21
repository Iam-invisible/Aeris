import BrowserCore
import Foundation

/// Asks Claude through the user's own Claude Code, so it uses their Claude plan. Wisp never sees the sign-in: it
/// runs the installed app as it is, with a question on standard input, and reads the answer (DECISIONS "Claude in
/// the chat"). One short-lived process per question and nothing between them, so it costs no memory while idle.
public enum ClaudeCode {
    /// Where Claude Code's installers put it. Apps opened from the Dock don't get the shell's PATH.
    static func places(home: String = NSHomeDirectory()) -> [String] {
        ["\(home)/.local/bin/claude", "\(home)/.claude/local/claude", "/opt/homebrew/bin/claude",
         "/usr/local/bin/claude", "\(home)/.npm-global/bin/claude", "\(home)/.bun/bin/claude"]
    }

    static func executable(in places: [String] = places()) -> URL? {
        places.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(filePath: $0) }
    }

    public static var isInstalled: Bool { executable() != nil }

    /// No tools, no hooks, plugins, MCP servers or CLAUDE.md, and no transcript on disk: only a question and an answer.
    static let arguments = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                            "--tools", "", "--strict-mcp-config", "--safe-mode", "--no-session-persistence",
                            "--effort", "low", "--system-prompt", ClaudePrompt.instructions]

    /// The answer so far, each time it grows. Ending the loop early (Stop, a new chat) ends the process.
    static func answer(to message: String, executable: URL? = executable()) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            guard let executable else { return continuation.finish(throwing: ClaudeFailure.notInstalled) }
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            process.environment = environment(for: executable)
            process.currentDirectoryURL = workingDirectory()
            let input = Pipe(), output = Pipe()
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            // Writing to a process that's already gone would otherwise end Wisp with SIGPIPE.
            _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
            do { try process.run() } catch { return continuation.finish(throwing: ClaudeFailure.other) }

            continuation.onTermination = { _ in if process.isRunning { process.terminate() } }
            let writer = input.fileHandleForWriting, reader = output.fileHandleForReading
            // A long page is more than a pipe holds, so writing waits until Claude Code reads it: off the main thread,
            // and apart from reading the answer.
            DispatchQueue.global(qos: .userInitiated).async {
                try? writer.write(contentsOf: Data(message.utf8))
                try? writer.close()
            }
            DispatchQueue.global(qos: .userInitiated).async {
                var stream = ClaudeStream()
                var buffer = Data()
                var chunk = [UInt8](repeating: 0, count: 65_536)
                while true {
                    // Plain `read`: it returns what's there, so words show as they're written.
                    let count = read(reader.fileDescriptor, &chunk, chunk.count)
                    if count < 0, errno == EINTR { continue }
                    guard count > 0 else { break }
                    buffer.append(contentsOf: chunk[..<count])
                    while let end = buffer.firstIndex(of: 0x0A) {
                        if stream.read(Data(buffer[buffer.startIndex..<end])) { continuation.yield(stream.text) }
                        buffer = Data(buffer[buffer.index(after: end)...])
                    }
                }
                if stream.read(buffer) { continuation.yield(stream.text) }
                process.waitUntilExit()
                if let failure = stream.failure {
                    continuation.finish(throwing: failure)
                } else if !stream.isFinished || stream.text.isEmpty {
                    // It ended without a result: an old version that doesn't know an option, or it was killed.
                    continuation.finish(throwing: ClaudeFailure.other)
                } else {
                    continuation.finish()
                }
            }
        }
    }

    /// Only what Claude Code needs to find its own sign-in. An API key in Wisp's environment isn't passed on: it would
    /// be billed instead of the plan the user picked this for.
    static func environment(for executable: URL, from own: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var result = own.filter { ["HOME", "USER", "LOGNAME", "SHELL", "TMPDIR", "LANG", "CLAUDE_CONFIG_DIR"].contains($0.key) }
        result["HOME"] = result["HOME"] ?? NSHomeDirectory()
        // Next to it too: installed with npm, it's a script that needs the node beside it.
        result["PATH"] = [executable.deletingLastPathComponent().path, "/opt/homebrew/bin", "/usr/local/bin",
                          "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
        return result
    }

    /// An empty folder of its own, so it never looks at the user's files.
    private static func workingDirectory() -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Wisp Claude", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
