import CryptoKit
import Foundation

/// Serialize playback preparation and cleanup, including any older per-user cache.
actor FirstRunFilm {
    static let shared = FirstRunFilm(cacheRoot: .cachesDirectory, application: Bundle.main.bundleURL)
    private static let sourceChecksum = "4d1d4eca34b7ad36d2627d766b33f735a90ad8778783834536e1e7ea1a9e5aa1"
    private let application: URL?
    private let directory: URL
    private let expectedBytes: Int
    private let checksum: String
    private var movie: URL { directory.appending(path: "Meadow.mp4") }

    init(cacheRoot: URL, application: URL? = nil, expectedBytes: Int = 60_009_023, checksum: String = FirstRunFilm.sourceChecksum) {
        self.application = application
        directory = cacheRoot.appending(path: "com.wisp.browser.FirstRun", directoryHint: .isDirectory)
        self.expectedBytes = expectedBytes
        self.checksum = checksum
    }

    /// Finder copies the whole signed bundle. Play directly from it even after
    /// ejecting the image, without making a second copy in the user's cache.
    func prepare() -> URL? {
        if let bundled = application?.appending(path: "Contents/Resources/Meadow.mp4"),
           validated(bundled) != nil { return bundled }
        if let cached = cachedMovie() { return cached }
        #if DEBUG
        var project = URL(filePath: #filePath)
        for _ in 0..<6 { project.deleteLastPathComponent() }
        if let local = stage(from: project.appending(path: "App/FirstRun/Meadow.mp4")) { return local }
        #endif
        return nil
    }

    private var ownsDirectory: Bool {
        let flags = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return flags?.isDirectory == true && flags?.isSymbolicLink == false
    }

    private func validated(_ url: URL) -> Data? {
        guard let flags = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              flags.isRegularFile == true, flags.isSymbolicLink == false, flags.fileSize == expectedBytes,
              let bytes = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        return digest == checksum ? bytes : nil
    }

    private func cachedMovie() -> URL? {
        guard ownsDirectory, validated(movie) != nil else { return nil }
        return movie
    }

    func stage(from source: URL) -> URL? {
        guard !Task.isCancelled, let bytes = validated(source) else { return nil }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            guard ownsDirectory, !Task.isCancelled else { return nil }
            try bytes.write(to: movie, options: .atomic)
            return movie
        } catch {
            // A full or read-only cache should not prevent playback from the installer.
            return source
        }
    }

    func discard() {
        discardCache()
        if application == Bundle.main.bundleURL {
            FirstRunApp.finishSetup()
        }
    }

    private func discardCache() {
        // Pin the cache directory for the unlink. A symlink or a swapped directory
        // must never let cleanup target another folder. Never remove a tree.
        let handle = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard handle >= 0 else { return }
        defer { close(handle) }
        _ = unlinkat(handle, movie.lastPathComponent, 0)
        _ = rmdir(directory.path) // succeeds only if empty
    }
}
