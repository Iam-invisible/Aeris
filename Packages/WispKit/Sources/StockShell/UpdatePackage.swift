import BrowserCore
import CryptoKit
import Foundation

/// Stage an update privately on the installation volume. The live bundle stays untouched until verification.
struct UpdatePackage: Sendable {
    let directory: URL
    var candidate: URL { directory.appending(path: "Aeris.app", directoryHint: .isDirectory) }

    init(for app: URL) throws {
        let files = FileManager.default
        guard files.isWritableFile(atPath: app.path), files.isWritableFile(atPath: app.deletingLastPathComponent().path),
              try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false
        else { throw UpdateFailure.location }
        directory = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
    }

    func discard() { try? FileManager.default.removeItem(at: directory) }

    func download(_ release: AerisRelease) async throws -> URL {
        guard release.digest != nil, (1...150_000_000).contains(release.size) else { throw UpdateFailure.archive }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(from: release.download)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
              response.expectedContentLength < 0 || response.expectedContentLength == release.size
        else { throw UpdateFailure.download }
        let file = directory.appending(path: release.download.lastPathComponent)
        try Data().write(to: file, options: .withoutOverwriting)
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        var buffer = Data()
        var total = 0
        for try await byte in stream {
            total += 1
            guard total <= release.size else { throw UpdateFailure.archive }
            buffer.append(byte)
            if buffer.count == 65536 {
                try Task.checkCancellation()
                try output.write(contentsOf: buffer)
                buffer.removeAll(keepingCapacity: true)
            }
        }
        try output.write(contentsOf: buffer)
        guard total == release.size else { throw UpdateFailure.archive }
        return file
    }

    func prepare(_ file: URL, release: AerisRelease, installed: URL) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count == release.size, release.digest == "sha256:" + digest else { throw UpdateFailure.archive }
        if file.pathExtension == "zip" { try extract(file) }
        else { try copyDiskImage(file) }
        try UpdateSignature.verify(candidate, installed: installed, expected: release.version)
    }

    // Read ZIP entries through stdout. No archive-controlled paths, links, permissions or
    // extended attributes are ever extracted into the filesystem.
    func extract(_ file: URL) throws {
        let listing = try run("/usr/bin/unzip", ["-Z1", file.path], limit: 256_000)
        guard let names = String(data: listing, encoding: .utf8) else { throw UpdateFailure.archive }
        var remaining = 256_000_000
        var seen = Set<String>()
        for name in names.split(separator: "\n").map(String.init) {
            let parts = name.components(separatedBy: "/")
            guard name.hasPrefix("Aeris.app/"), !parts.contains(".."), !parts.contains("."),
                  name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_./ ".contains($0)) }),
                  seen.insert(name.lowercased()).inserted, seen.count <= 1024 else { throw UpdateFailure.archive }
            if name.hasSuffix("/") || parts.last?.hasPrefix("._") == true { continue }
            guard name.hasPrefix("Aeris.app/Contents/"), !parts.contains("") else { throw UpdateFailure.archive }
            let target = directory.appending(path: name)
            let bytes = try run("/usr/bin/unzip", ["-p", file.path, name], limit: remaining)
            remaining -= bytes.count
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: target, options: .withoutOverwriting)
            if name == "Aeris.app/Contents/MacOS/Aeris" {
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
            }
        }
    }

    private func copyDiskImage(_ file: URL) throws {
        try UpdateSignature.checkTeam(file)
        let mount = directory.appending(path: "Volume")
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: false)
        try run("/usr/bin/hdiutil", ["attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount.path, file.path])
        defer { _ = try? run("/usr/bin/hdiutil", ["detach", mount.path]) }
        let app = mount.appending(path: "Aeris.app")
        guard try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { throw UpdateFailure.archive }
        try UpdateSignature.checkTeam(app)
        try FileManager.default.copyItem(at: app, to: candidate)
    }

    @discardableResult
    private func run(_ path: String, _ args: [String], limit: Int = 65536) throws -> Data {
        let job = Process(), pipe = Pipe()
        job.executableURL = URL(filePath: path)
        job.arguments = args
        job.standardInput = FileHandle.nullDevice
        job.standardOutput = pipe
        job.standardError = FileHandle.nullDevice
        job.environment = ["PATH": "/usr/bin:/bin"]
        try job.run()
        defer { if job.isRunning { job.terminate() }; job.waitUntilExit() }
        var result = Data()
        while let part = try pipe.fileHandleForReading.read(upToCount: 65536), !part.isEmpty {
            guard result.count + part.count <= limit else { throw UpdateFailure.archive }
            result.append(part)
        }
        job.waitUntilExit()
        guard job.terminationStatus == 0 else { throw UpdateFailure.archive }
        return result
    }
}
