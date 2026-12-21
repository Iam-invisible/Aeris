import AVFoundation
import Foundation
import Testing
@testable import Shell

struct FirstRunFilmTests {
    private let root = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private var folder: URL { root.appending(path: "com.wisp.browser.FirstRun") }
    private var movie: URL { folder.appending(path: "Meadow.mp4") }
    private var film: FirstRunFilm {
        FirstRunFilm(cacheRoot: root, application: root.appending(path: "Aeris.app"), expectedBytes: 3,
                     checksum: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test @MainActor func skyHandoffMatchesTheEndOfTheShippedFilm() async throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../App/FirstRun/Meadow.mp4").standardizedFileURL
        let duration = try await AVURLAsset(url: source).load(.duration)
        #expect(duration.seconds == 15)
        #expect(IntroOverlayController.sky == duration)
    }

    @Test func copiedAppPlaysDirectlyAndResumesWithoutAnInstallerOrCache() async throws {
        let resources = root.appending(path: "Aeris.app/Contents/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let recording = resources.appending(path: "Meadow.mp4")
        try Data("abc".utf8).write(to: recording)
        let first = await film.prepare()
        let resumed = await film.prepare()
        #expect(first == recording)
        #expect(resumed == recording)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        // A test fixture or another installation must never be replaced.
        await film.discard()
        #expect(try Data(contentsOf: recording) == Data("abc".utf8))
    }

    @Test func rejectsDamagedBundledMovieAndFallsBackToValidCache() async throws {
        let resources = root.appending(path: "Aeris.app/Contents/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("bad".utf8).write(to: resources.appending(path: "Meadow.mp4"))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("abc".utf8).write(to: movie)
        let playback = await film.prepare()
        #expect(playback == movie)
    }

    @Test func retainsInterruptedSetupAndDiscardsOnlyThePlaybackCopy() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appending(path: "source.mp4")
        let bytes = Data("abc".utf8)
        try bytes.write(to: original)
        let session = film
        let staged = await session.stage(from: original)
        #expect(staged == movie)
        #expect(try Data(contentsOf: movie) == bytes)
        // A new process after quitting mid-tour can recover without the installer.
        let resumed = film
        let playback = await resumed.prepare()
        #expect(playback == movie)
        let unrelated = folder.appending(path: "other.mp4")
        try bytes.write(to: unrelated)
        await resumed.discard()
        await resumed.discard()
        #expect(!FileManager.default.fileExists(atPath: movie.path))
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try Data(contentsOf: unrelated) == bytes)
    }

    @Test func rejectsUnrecognizedRecording() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appending(path: "wrong.mp4")
        try Data("xyz".utf8).write(to: source)
        let result = await film.stage(from: source)
        #expect(result == nil)
        #expect(!FileManager.default.fileExists(atPath: movie.path))
    }

    @Test func neverFollowsCacheFolderSymlink() async throws {
        let other = root.appending(path: "other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = other.appending(path: "Meadow.mp4")
        try Data("abc".utf8).write(to: file)
        try FileManager.default.createSymbolicLink(at: folder, withDestinationURL: other)
        await film.discard()
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func doesNotDeleteDirectoriesNamedLikeMovie() async throws {
        try FileManager.default.createDirectory(at: movie, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        await film.discard()
        #expect(FileManager.default.fileExists(atPath: movie.path))
    }
}
