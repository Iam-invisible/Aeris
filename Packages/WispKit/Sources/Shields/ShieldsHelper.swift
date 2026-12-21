import BrowserCore
import Foundation

/// Runs `ShieldsUpdater` in a child process: the app launches its own executable with a flag, the child
/// builds the lists and exits. Converting ~140k filters briefly needs ~200 MB, and about half of that would
/// otherwise stay in the browser's process for good. The app then only maps the compiled files, which
/// costs next to nothing.
public enum ShieldsHelper {
    static let flag = "--wisp-shields-helper"

    /// Call first thing at launch. In the helper process this does the update and exits (never returns);
    /// in the normal app it returns false straight away.
    @MainActor
    public static func runIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return false }
        let requestURL = URL(fileURLWithPath: arguments[index + 1])
        Task { @MainActor in
            do {
                let request = try JSONDecoder().decode(ShieldsUpdateRequest.self, from: Data(contentsOf: requestURL))
                _ = try await ShieldsUpdater.run(request)
                exit(0)
            } catch {
                FileHandle.standardError.write(Data(error.localizedDescription.utf8))
                exit(1)
            }
        }
        RunLoop.main.run()
        return true
    }

    public struct Failure: Error, LocalizedError {
        public let message: String
        public var errorDescription: String? { message }
    }

    /// Runs one update in a helper process and waits for it to finish.
    static func runOutOfProcess(_ request: ShieldsUpdateRequest) async throws {
        guard let executable = Bundle.main.executableURL else { throw Failure(message: "\(Brand.name)'s executable is missing.") }
        try FileManager.default.createDirectory(at: request.directory, withIntermediateDirectories: true)
        let requestURL = request.directory.appendingPathComponent("request.json")
        try JSONEncoder().encode(request).write(to: requestURL, options: .atomic)

        let process = Process()
        process.executableURL = executable
        process.arguments = [flag, requestURL.path]
        process.qualityOfService = .utility
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        try? FileManager.default.removeItem(at: requestURL)
        guard status == 0 else {
            let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            throw Failure(message: message.isEmpty ? "The filter-list update stopped (code \(status))." : message)
        }
    }
}
