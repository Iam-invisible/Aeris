import Foundation
import Testing
@testable import BrowserCore

@Suite("Spotify mini player")
struct NowPlayingTests {
    let start = Date(timeIntervalSince1970: 1_000)

    func song(_ state: NowPlaying.State = .playing, position: TimeInterval = 10) -> NowPlaying {
        NowPlaying(trackID: "spotify:track:abc", title: "Song", artist: "Band", duration: 200, state: state,
                   position: position, positionDate: start)
    }

    @Test func positionCountsOnWhilePlaying() {
        #expect(song().position(at: start.addingTimeInterval(5)) == 15)
        #expect(song(.paused).position(at: start.addingTimeInterval(5)) == 10)
    }

    @Test func positionStaysInsideTheSong() {
        #expect(song().position(at: start.addingTimeInterval(500)) == 200)
        #expect(song().progress(at: start.addingTimeInterval(500)) == 1)
        #expect(song().seeking(to: -4, at: start).position == 0)
        #expect(song().seeking(to: 50, at: start).progress(at: start) == 0.25)
    }

    @Test func readsTheBroadcast() {
        let info: [AnyHashable: Any] = ["Name": "Song", "Artist": "Band", "Album": "Record", "Track ID": "spotify:track:abc",
                                        "Duration": 200_000, "Playback Position": 12.5, "Player State": "Playing"]
        let now = SpotifyBroadcast.nowPlaying(from: info, previous: nil, at: start)
        #expect(now == NowPlaying(trackID: "spotify:track:abc", title: "Song", artist: "Band", album: "Record", duration: 200,
                                  state: .playing, position: 12.5, positionDate: start))
    }

    @Test func sameSongKeepsCoverAndSwitches() {
        var previous = song()
        previous.artworkURL = URL(string: "https://i.scdn.co/image/x")
        previous.shuffling = true
        let info: [AnyHashable: Any] = ["Name": "Song", "Track ID": "spotify:track:abc", "Player State": "Paused",
                                        "Playback Position": 30]
        let now = SpotifyBroadcast.nowPlaying(from: info, previous: previous, at: start)
        #expect(now?.artworkURL == previous.artworkURL)
        #expect(now?.shuffling == true)
        #expect(now?.duration == 200)
        #expect(now?.state == .paused)

        let other = SpotifyBroadcast.nowPlaying(from: ["Name": "Next", "Track ID": "spotify:track:def"], previous: previous)
        #expect(other?.artworkURL == nil)
    }

    @Test func stoppedWithNothingLoadedIsNothing() {
        #expect(SpotifyBroadcast.nowPlaying(from: ["Player State": "Stopped"], previous: nil) == nil)
        #expect(SpotifyBroadcast.nowPlaying(from: ["Player State": "Stopped", "Track ID": "spotify:track:a"], previous: nil) == nil)
    }

    @Test func ads() {
        #expect(NowPlaying(trackID: "spotify:ad:123", title: "", artist: "").isAd)
        #expect(!song().isAd)
    }

    @Test func artworkHelpers() {
        #expect(SpotifyArtwork.oEmbedURL(for: "spotify:track:abc")?.absoluteString
            == "https://open.spotify.com/oembed?url=spotify:track:abc")
        #expect(SpotifyArtwork.oEmbedURL(for: "spotify:ad:1") == nil)
        let big = URL(string: "https://i.scdn.co/image/ab67616d0000b273ffee")!
        #expect(SpotifyArtwork.smaller(big).absoluteString == "https://i.scdn.co/image/ab67616d00001e02ffee")
    }

    @Test func times() {
        #expect(PlaybackTime.text(0) == "0:00")
        #expect(PlaybackTime.text(187.9) == "3:07")
        #expect(PlaybackTime.text(3723) == "1:02:03")
    }

    @Test func stylesCycle() {
        #expect(MiniPlayerStyle.mini.next == .vinyl)
        #expect(MiniPlayerStyle.aura.next == .mini)
    }
}

@Suite("Cover palette")
struct CoverPaletteTests {
    func pixels(_ colors: [(UInt8, UInt8, UInt8)]) -> [UInt8] {
        colors.flatMap { [$0.0, $0.1, $0.2, 255] }
    }

    @Test func vividColorsComeFirstAndApart() {
        let rgba = pixels([(250, 20, 20), (245, 25, 22), (20, 20, 240), (30, 30, 30), (128, 128, 128)])
        let colors = CoverPalette.colors(rgba: rgba, count: 3)
        #expect(colors.count == 3)
        // The two vivid colors lead (in either order), and the near-copy of the red is skipped.
        let firstTwo = colors.prefix(2)
        #expect(firstTwo.contains { $0.red > 0.9 && $0.blue < 0.2 })
        #expect(firstTwo.contains { $0.blue > 0.9 })
        #expect(colors.filter { $0.red > 0.9 }.count == 1)
    }

    @Test func grayCoverStillFills() {
        let colors = CoverPalette.colors(rgba: pixels(Array(repeating: (100, 100, 100), count: 4)), count: 4)
        #expect(colors.count == 4)
    }

    @Test func transparentOrEmptyGivesNothing() {
        #expect(CoverPalette.colors(rgba: []) == [])
        #expect(CoverPalette.colors(rgba: [255, 0, 0, 0]) == [])
    }
}

@Suite("Spotify web player reports")
struct SpotifyWebReportTests {
    let start = Date(timeIntervalSince1970: 2_000)

    @Test func readsAReport() {
        let body: [String: Any] = ["title": "Song", "artist": "Band", "album": "Record",
                                   "artwork": "https://i.scdn.co/image/abc", "playing": true, "position": 21,
                                   "duration": 286, "shuffle": true, "repeat": false]
        let now = SpotifyWebReport.nowPlaying(from: body, previous: nil, at: start)
        #expect(now == NowPlaying(trackID: "web:Song|Band", title: "Song", artist: "Band", album: "Record", duration: 286,
                                  artworkURL: URL(string: "https://i.scdn.co/image/abc"), state: .playing, position: 21,
                                  positionDate: start, shuffling: true, repeating: false))
    }

    @Test func goneOrEmptyIsNothing() {
        #expect(SpotifyWebReport.nowPlaying(from: ["gone": true, "title": "Song"], previous: nil) == nil)
        #expect(SpotifyWebReport.nowPlaying(from: ["title": ""], previous: nil) == nil)
    }

    @Test func sameSongKeepsWhatTheReportLacks() {
        let previous = NowPlaying(trackID: "web:Song|Band", title: "Song", artist: "Band", duration: 200,
                                  artworkURL: URL(string: "https://i.scdn.co/image/abc"), state: .playing,
                                  position: 10, positionDate: start)
        let now = SpotifyWebReport.nowPlaying(from: ["title": "Song", "artist": "Band", "playing": false],
                                              previous: previous, at: start.addingTimeInterval(5))
        #expect(now?.duration == 200)
        #expect(now?.artworkURL == previous.artworkURL)
        #expect(now?.position == 15)
        #expect(now?.state == .paused)
    }

    @Test func onlySafeCoverAddresses() {
        let now = SpotifyWebReport.nowPlaying(from: ["title": "A", "artwork": "javascript:alert(1)"], previous: nil)
        #expect(now?.artworkURL == nil)
    }

    @Test func webPlayerAddresses() {
        func web(_ id: String) -> String? {
            NowPlaying(trackID: id, title: "A", artist: "B").webPlayerURL?.absoluteString
        }
        #expect(web("spotify:track:4uLU6hMCjMI75M1A2tKUQC") == "https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC")
        #expect(web("spotify:episode:abc123") == "https://open.spotify.com/episode/abc123")
        #expect(web("https://open.spotify.com/track/xyz") == "https://open.spotify.com/track/xyz")
        #expect(web("spotify:ad:123") == nil)
        #expect(web("spotify:track:../../evil") == nil)
        #expect(web("https://example.com/track/1") == nil)
    }
}
