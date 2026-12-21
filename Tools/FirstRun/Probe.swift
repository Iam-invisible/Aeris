import AVFoundation
import Foundation

/// Exercise the real running-bundle checks in a disposable app, without touching
/// browser settings, the real cache, or any installed copies of Wisp.
@main struct Probe {
    static func main() async throws {
        let args = CommandLine.arguments
        let app = args.count == 3 ? URL(filePath: args[2], directoryHint: .isDirectory) : Bundle.main.bundleURL
        let cache = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let film = FirstRunFilm(cacheRoot: cache, application: app)
        let movie = app.appending(path: "Contents/Resources/Meadow.mp4")
        let archive = app.appending(path: "Contents/Resources/AfterSetup.zip")
        let files = FileManager.default
        let source = await film.prepare()
        if args[1] == "clean" {
            precondition(source == nil)
            await film.discard()
            print("Reopened movie-free build")
            return
        }
        guard let source, source.path == movie.path else { print("No bundled film"); exit(2) }
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        let video = try await asset.loadTracks(withMediaType: .video)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        let size = try await video[0].load(.naturalSize)
        let fps = try await video[0].load(.nominalFrameRate)
        precondition(duration.seconds == 15 && size.width == 3840 && size.height == 2160 && fps == 48 && !audio.isEmpty)
        print("Verified bundled film", duration.seconds, size, fps, "fps and audio")
        precondition(!files.fileExists(atPath: cache.path))
        if args[1] == "inspect" {
            let player = AVPlayer(url: source)
            player.isMuted = true
            player.actionAtItemEnd = .pause
            let start = ContinuousClock.now
            player.play()
            while player.currentTime().seconds < duration.seconds - 0.025 {
                guard player.currentItem?.status != .failed, start.duration(to: .now) < .seconds(50) else {
                    print("Playback stopped early", player.currentTime().seconds)
                    exit(4)
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            print("Played through the sky transition", player.currentTime().seconds)
        }
        if args[1] == "finish" || args[1] == "readonly" {
            precondition(args.count == 2)
            await film.discard()
            let retained = args[1] == "readonly"
            guard files.fileExists(atPath: movie.path) == retained,
                  files.fileExists(atPath: archive.path) == retained else {
                print("Unexpected cleanup result")
                exit(3)
            }
        }
    }
}
