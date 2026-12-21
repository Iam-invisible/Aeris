import BrowserCore
import CryptoKit
import Foundation
import Security

/// Installs the Proton VPN app without leaving Wisp: reads Proton's own update feed, downloads the newest stable
/// release, checks it, and copies the app into Applications.
///
/// Why each check: the download must match Proton's Ed25519 signature (the public key Proton's app ships with,
/// `SUPublicEDKey`), its size and SHA-256 from the feed, and the app inside must be signed by Proton's Developer ID
/// team. Anything else is thrown away unopened. macOS still runs its own Gatekeeper check the first time the app
/// opens. Nothing here runs until the person asks for Proton VPN (setup, the Mods store or the Install button).
enum ProtonVPNInstaller {
    struct Failure: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// Runs every step, reporting each one, and returns where the app was installed.
    static func install(progress: @escaping @MainActor @Sendable (VPNInstallStep) -> Void) async throws -> URL {
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("WispProtonVPN-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        await progress(.finding)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let feed: Data
        do {
            (feed, _) = try await session.data(from: VPNProvider.protonFeedURL)
        } catch {
            throw Failure("Couldn't reach Proton. Check your connection and try again.")
        }
        guard let release = SparkleFeed.latestStable(in: SparkleFeed.releases(in: feed),
                                                     systemVersion: ProcessInfo.processInfo.operatingSystemVersion)
        else { throw Failure("Proton VPN doesn't have a version for this Mac.") }

        let image = work.appendingPathComponent("ProtonVPN.dmg")
        try await download(release, to: image, session: session, progress: progress)

        await progress(.checking)
        try await Task.detached(priority: .userInitiated) { try verify(image, release: release) }.value

        await progress(.installing)
        let installed = try await Task.detached(priority: .userInitiated) {
            try copyApp(from: image, mountPoint: work.appendingPathComponent("mount", isDirectory: true))
        }.value
        await progress(.installed)
        return installed
    }

    // MARK: Download

    private static func download(_ release: SparkleRelease, to destination: URL, session: URLSession,
                                 progress: @escaping @MainActor @Sendable (VPNInstallStep) -> Void) async throws {
        let total = release.length
        await progress(.downloading(fraction: 0, total: total))
        let finished: Result<Void, Error> = await withCheckedContinuation { continuation in
            let task = session.downloadTask(with: release.url) { file, response, error in
                if let error { return continuation.resume(returning: .failure(error)) }
                guard let file, (response as? HTTPURLResponse)?.statusCode == 200 else {
                    return continuation.resume(returning: .failure(Failure("download failed")))
                }
                // The temporary file is deleted when this returns, so move it now.
                do {
                    try FileManager.default.moveItem(at: file, to: destination)
                    continuation.resume(returning: .success(()))
                } catch {
                    continuation.resume(returning: .failure(error))
                }
            }
            task.resume()
            Task {
                while task.state == .running {
                    let expected = total ?? (task.countOfBytesExpectedToReceive > 0 ? task.countOfBytesExpectedToReceive : nil)
                    let fraction = expected.map { Double(task.countOfBytesReceived) / Double(max($0, 1)) } ?? 0
                    await progress(.downloading(fraction: min(fraction, 1), total: expected))
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }
        if case .failure = finished {
            throw Failure("Couldn't download Proton VPN. Check your connection and try again.")
        }
        // The polling loop can stop before its last update, so finish the bar before "Checking…".
        await progress(.downloading(fraction: 1, total: total))
    }

    // MARK: Checks

    /// Size, SHA-256 and Proton's Ed25519 signature, all against the feed and the key in Proton's app.
    private static func verify(_ image: URL, release: SparkleRelease) throws {
        let broken = Failure("The download didn't match Proton's signature, so \(Brand.name) deleted it.")
        let size = (try? image.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init)
        if let length = release.length, length != size { throw broken }
        let data = try Data(contentsOf: image, options: .alwaysMapped)
        if let expected = release.sha256, !expected.isEmpty {
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == expected else { throw broken }
        }
        guard let signatureText = release.edSignature, let signature = Data(base64Encoded: signatureText),
              let keyData = Data(base64Encoded: VPNProvider.protonPublicEDKey),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
              key.isValidSignature(signature, for: data) else { throw broken }
    }

    /// The app's code signature: Apple-anchored, Proton's bundle ID and Developer ID team, every nested part intact.
    private static func verifyCodeSignature(_ app: URL) throws {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(VPNProvider.protonCodeRequirement as CFString, [], &requirement) == errSecSuccess,
              let requirement else { throw Failure("\(Brand.name) couldn't check Proton VPN's signature.") }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
            throw Failure("This copy of Proton VPN isn't signed by Proton, so \(Brand.name) didn't install it.")
        }
    }

    // MARK: Install

    /// Mounts the disk image read-only, checks the app and copies it into Applications (or ~/Applications when
    /// Applications can't be written to), then unmounts.
    private static func copyApp(from image: URL, mountPoint: URL) throws -> URL {
        try FileManager.default.createDirectory(at: mountPoint, withIntermediateDirectories: true)
        // "Y" answers a license prompt if the image ever has one, so hdiutil can't wait forever.
        guard run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mountPoint.path,
                                       image.path], input: "Y\n") else {
            throw Failure("\(Brand.name) couldn't open the Proton VPN download.")
        }
        defer { _ = run("/usr/bin/hdiutil", ["detach", mountPoint.path, "-force"]) }

        let items = (try? FileManager.default.contentsOfDirectory(at: mountPoint, includingPropertiesForKeys: nil)) ?? []
        guard let app = items.first(where: { url in
            url.pathExtension == "app" && Bundle(url: url)?.bundleIdentifier == VPNProvider.proton.appBundleID
        }) else { throw Failure("The download didn't have the Proton VPN app in it.") }
        try verifyCodeSignature(app)

        let system = URL(fileURLWithPath: "/Applications", isDirectory: true)
        let folder = FileManager.default.isWritableFile(atPath: system.path)
            ? system
            : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(app.lastPathComponent)
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            throw Failure("There's already a \(app.deletingPathExtension().lastPathComponent) in \(folder.lastPathComponent). Open it to sign in.")
        }
        // ditto keeps the app's symlinks, extended attributes and signature exactly as they are.
        guard run("/usr/bin/ditto", [app.path, destination.path]) else {
            throw Failure("\(Brand.name) couldn't copy Proton VPN into \(folder.lastPathComponent).")
        }
        return destination
    }

    /// Runs a system tool and waits; true when it exits cleanly.
    private static func run(_ tool: String, _ arguments: [String], input: String? = nil) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardInput = pipe
        do { try process.run() } catch { return false }
        if let input { pipe.fileHandleForWriting.write(Data(input.utf8)) }
        try? pipe.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
