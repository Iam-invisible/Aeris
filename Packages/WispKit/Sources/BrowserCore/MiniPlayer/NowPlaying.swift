import Foundation

/// What Spotify is playing, as Wisp knows it: the song, where in it Spotify was at `positionDate`, and the
/// player's switches. The position moves on its own while playing (`position(at:)`), so the progress line
/// can tick without asking Spotify every second.
///
/// Why a value type here: the player model (Features/MiniPlayer) gets updates from two places, Spotify's
/// "playback changed" broadcast and its scripting answers, and both turn into this one value.
public struct NowPlaying: Equatable, Sendable {
    public enum State: String, Sendable {
        case playing, paused, stopped
    }

    /// "spotify:track:…" (or "spotify:episode:…").
    public var trackID: String
    public var title: String
    public var artist: String
    public var album: String
    /// Seconds; 0 when unknown.
    public var duration: TimeInterval
    public var artworkURL: URL?
    public var state: State
    /// Seconds into the song at `positionDate`.
    public var position: TimeInterval
    public var positionDate: Date
    /// Nil until Spotify's scripting has answered (the broadcast doesn't carry them).
    public var shuffling: Bool?
    public var repeating: Bool?

    public init(trackID: String, title: String, artist: String, album: String = "", duration: TimeInterval = 0,
                artworkURL: URL? = nil, state: State = .paused, position: TimeInterval = 0, positionDate: Date = .now,
                shuffling: Bool? = nil, repeating: Bool? = nil) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkURL = artworkURL
        self.state = state
        self.position = position
        self.positionDate = positionDate
        self.shuffling = shuffling
        self.repeating = repeating
    }

    public var isPlaying: Bool { state == .playing }

    /// Where the song is at `date`, counting on from the last known position while playing.
    public func position(at date: Date) -> TimeInterval {
        var value = position
        if isPlaying { value += max(0, date.timeIntervalSince(positionDate)) }
        return duration > 0 ? min(max(0, value), duration) : max(0, value)
    }

    /// 0…1 through the song at `date` (0 when the length is unknown).
    public func progress(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        return position(at: date) / duration
    }

    /// The same song moved to `seconds`, as of `date` (for a scrub before Spotify confirms it).
    public func seeking(to seconds: TimeInterval, at date: Date = .now) -> NowPlaying {
        var copy = self
        copy.position = duration > 0 ? min(max(0, seconds), duration) : max(0, seconds)
        copy.positionDate = date
        return copy
    }

    /// An ad Spotify plays between songs (free accounts): shown without controls that wouldn't work.
    public var isAd: Bool { trackID.hasPrefix("spotify:ad:") }

    /// A link that opens this song in Spotify.
    public var spotifyURL: URL? { URL(string: trackID) }

    /// The song's page in Spotify's web player ("spotify:track:ID" → open.spotify.com/track/ID), for the side
    /// panel. Nil for ads and anything that isn't a track, episode or show.
    public var webPlayerURL: URL? {
        if let url = URL(string: trackID), url.scheme == "https", url.host() == "open.spotify.com" { return url }
        let parts = trackID.split(separator: ":")
        guard parts.count == 3, parts[0] == "spotify", ["track", "episode", "show"].contains(parts[1]),
              parts[2].allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])")
    }
}

/// Reads Spotify's "com.spotify.client.PlaybackStateChanged" broadcast. Its user info has the song's name,
/// artist, album, "Track ID", "Duration" (milliseconds), "Playback Position" (seconds) and "Player State".
public enum SpotifyBroadcast {
    public static let name = "com.spotify.client.PlaybackStateChanged"
    public static let bundleID = "com.spotify.client"

    /// The broadcast as a `NowPlaying`, or nil when nothing is loaded (stopped with no song).
    /// `previous` keeps the cover and switches when it's the same song, since the broadcast doesn't carry them.
    public static func nowPlaying(from info: [AnyHashable: Any], previous: NowPlaying?, at date: Date = .now) -> NowPlaying? {
        let stateText = (info["Player State"] as? String)?.lowercased() ?? ""
        let state = NowPlaying.State(rawValue: stateText) ?? .paused
        guard let trackID = info["Track ID"] as? String, !trackID.isEmpty else { return nil }
        if state == .stopped, (info["Name"] as? String ?? "").isEmpty { return nil }
        let same = previous?.trackID == trackID
        return NowPlaying(
            trackID: trackID,
            title: info["Name"] as? String ?? (same ? previous?.title ?? "" : ""),
            artist: info["Artist"] as? String ?? (same ? previous?.artist ?? "" : ""),
            album: info["Album"] as? String ?? (same ? previous?.album ?? "" : ""),
            duration: number(info["Duration"]).map { $0 / 1000 } ?? (same ? previous?.duration ?? 0 : 0),
            artworkURL: same ? previous?.artworkURL : nil,
            state: state,
            position: number(info["Playback Position"]) ?? 0,
            positionDate: date,
            shuffling: previous?.shuffling,
            repeating: previous?.repeating)
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: value
        case let value as Int: Double(value)
        case let value as NSNumber: value.doubleValue
        case let value as String: Double(value)
        default: nil
        }
    }
}

/// Small helpers for Spotify's cover art.
public enum SpotifyArtwork {
    /// Spotify's public oEmbed page for a song, whose "thumbnail_url" is the cover. Used before Wisp may
    /// script Spotify (or when it may not), since that needs no permission and no account.
    public static func oEmbedURL(for trackID: String) -> URL? {
        guard trackID.hasPrefix("spotify:track:") || trackID.hasPrefix("spotify:episode:") else { return nil }
        var components = URLComponents(string: "https://open.spotify.com/oembed")
        components?.queryItems = [URLQueryItem(name: "url", value: trackID)]
        return components?.url
    }

    /// The cover in Spotify's 300-pixel size instead of 640 (Wisp never shows it bigger than ~200 points,
    /// so this saves memory and bandwidth). Other URLs are returned as they are.
    public static func smaller(_ url: URL) -> URL {
        let text = url.absoluteString
        guard text.contains("ab67616d0000b273") else { return url }
        return URL(string: text.replacingOccurrences(of: "ab67616d0000b273", with: "ab67616d00001e02")) ?? url
    }
}

/// "3:07", "1:02:03".
public enum PlaybackTime {
    public static func text(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds.rounded(.down)))
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs) : String(format: "%d:%02d", minutes, secs)
    }
}

/// Reads what Wisp's script in a Spotify web player tab (open.spotify.com) reports: the page's media session
/// (title, artist, album, cover) plus the player bar's position, length, shuffle and repeat.
public enum SpotifyWebReport {
    /// Nil when the report says the player is gone (the tab left Spotify) or has no song.
    public static func nowPlaying(from body: [String: Any], previous: NowPlaying?, at date: Date = .now) -> NowPlaying? {
        guard body["gone"] as? Bool != true, let title = body["title"] as? String, !title.isEmpty else { return nil }
        let artist = body["artist"] as? String ?? ""
        // The web player doesn't expose the song's ID reliably; title and artist identify it well enough here.
        let trackID = "web:\(title)|\(artist)"
        let same = previous?.trackID == trackID
        let playing = body["playing"] as? Bool ?? false
        var position = number(body["position"]) ?? previous.map { $0.position(at: date) } ?? 0
        if !same, number(body["position"]) == nil { position = 0 }
        return NowPlaying(
            trackID: trackID, title: title, artist: artist, album: body["album"] as? String ?? "",
            duration: number(body["duration"]) ?? (same ? previous?.duration ?? 0 : 0),
            artworkURL: (body["artwork"] as? String).flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
                ?? (same ? previous?.artworkURL : nil),
            state: playing ? .playing : .paused, position: position, positionDate: date,
            shuffling: body["shuffle"] as? Bool, repeating: body["repeat"] as? Bool)
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: value
        case let value as Int: Double(value)
        case let value as NSNumber: value.doubleValue
        default: nil
        }
    }
}
