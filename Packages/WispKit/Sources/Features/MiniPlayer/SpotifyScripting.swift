import AppKit
import BrowserCore
import CoreServices

/// Talks to Spotify with raw Apple Events: play, pause, skip, scrub, shuffle, repeat, and reading the song.
///
/// Why raw events rather than `NSAppleScript`: no script compiler loaded, safe to call off the main thread,
/// and each call is one small message. Every function here blocks for a moment (Spotify answers in a few
/// milliseconds, a permission prompt waits for the person), so callers run them in a detached task.
/// The codes come from Spotify's scripting dictionary (`sdef /Applications/Spotify.app`).
enum SpotifyScripting {
    enum Access: Sendable {
        case granted, notAsked, denied, notRunning
    }

    enum Command: String, Sendable {
        case next = "Next", previous = "Prev", playPause = "PlPs", play = "Play", pause = "Paus"
    }

    /// What Spotify's scripting says about the song and the player.
    struct Snapshot: Sendable {
        var trackID: String
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval
        var artworkURL: URL?
        var state: NowPlaying.State
        var position: TimeInterval
        var shuffling: Bool?
        var repeating: Bool?
    }

    /// Whether Wisp may control Spotify. With `asking`, macOS shows its "Wisp wants to control Spotify" prompt
    /// if it hasn't yet, and this waits for the answer.
    static func access(asking: Bool) -> Access {
        let target = NSAppleEventDescriptor(bundleIdentifier: SpotifyBroadcast.bundleID)
        guard let address = target.aeDesc else { return .notRunning }
        // Asking needs a real event; checking quietly can use wildcards.
        let status = AEDeterminePermissionToAutomateTarget(address, asking ? code("core") : code("****"),
                                                           asking ? code("getd") : code("****"), asking)
        switch status {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(procNotFound): return .notRunning
        default: return .notAsked
        }
    }

    static func perform(_ command: Command) {
        _ = try? send("spfy", command.rawValue)
    }

    static func setPosition(_ seconds: TimeInterval) {
        set("pPos", NSAppleEventDescriptor(double: seconds))
    }

    static func setShuffling(_ on: Bool) {
        set("pShu", NSAppleEventDescriptor(boolean: on))
    }

    static func setRepeating(_ on: Bool) {
        set("pRep", NSAppleEventDescriptor(boolean: on))
    }

    /// The player's position and state, for keeping the progress line honest.
    static func position() -> (TimeInterval, NowPlaying.State)? {
        guard let position = get("pPos")?.doubleValue, let state = get("pPlS").map(state(from:)) else { return nil }
        return (position, state)
    }

    /// The song and every switch, or nil when nothing is loaded (or Spotify didn't answer).
    static func snapshot() -> Snapshot? {
        guard let trackID = get("ID  ", ofTrack: true)?.stringValue, !trackID.isEmpty else { return nil }
        let rawDuration = get("pDur", ofTrack: true).map { Double($0.int32Value) } ?? 0
        return Snapshot(
            trackID: trackID,
            title: get("pnam", ofTrack: true)?.stringValue ?? "",
            artist: get("pArt", ofTrack: true)?.stringValue ?? "",
            album: get("pAlb", ofTrack: true)?.stringValue ?? "",
            // The dictionary says seconds, but Spotify answers in milliseconds.
            duration: rawDuration > 20_000 ? rawDuration / 1000 : rawDuration,
            artworkURL: get("aUrl", ofTrack: true)?.stringValue.flatMap(URL.init(string:)),
            state: get("pPlS").map(state(from:)) ?? .paused,
            position: get("pPos")?.doubleValue ?? 0,
            shuffling: get("pShu")?.booleanValue,
            repeating: get("pRep")?.booleanValue)
    }

    // MARK: Events

    private static func state(from descriptor: NSAppleEventDescriptor) -> NowPlaying.State {
        switch descriptor.enumCodeValue {
        case code("kPSP"): .playing
        case code("kPSS"): .stopped
        default: .paused
        }
    }

    private static func get(_ property: String, ofTrack: Bool = false) -> NSAppleEventDescriptor? {
        let container = ofTrack ? specifier("pTrk", in: .null()) : .null()
        guard let reply = try? send("core", "getd", direct: specifier(property, in: container)) else { return nil }
        return reply.paramDescriptor(forKeyword: code("----"))
    }

    private static func set(_ property: String, _ value: NSAppleEventDescriptor) {
        _ = try? send("core", "setd", direct: specifier(property, in: .null()), data: value)
    }

    /// "property `code` of `container`" as an object specifier.
    private static func specifier(_ property: String, in container: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let specifier = NSAppleEventDescriptor.record().coerce(toDescriptorType: code("obj ")) ?? .record()
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code("prop")), forKeyword: code("want"))
        specifier.setDescriptor(NSAppleEventDescriptor(enumCode: code("prop")), forKeyword: code("form"))
        specifier.setDescriptor(NSAppleEventDescriptor(typeCode: code(property)), forKeyword: code("seld"))
        specifier.setDescriptor(container, forKeyword: code("from"))
        return specifier
    }

    /// Sends one event and waits up to two seconds. Never shows UI: the permission prompt only comes from
    /// `access(asking: true)`, which the person starts by pressing a control.
    private static func send(_ eventClass: String, _ eventID: String, direct: NSAppleEventDescriptor? = nil,
                             data: NSAppleEventDescriptor? = nil) throws -> NSAppleEventDescriptor? {
        let event = NSAppleEventDescriptor.appleEvent(
            withEventClass: code(eventClass), eventID: code(eventID),
            targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: SpotifyBroadcast.bundleID),
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let direct { event.setParam(direct, forKeyword: code("----")) }
        if let data { event.setParam(data, forKeyword: code("data")) }
        let reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 2)
        if let error = reply.paramDescriptor(forKeyword: code("errn")), error.int32Value != 0 { return nil }
        return reply
    }

    /// "pPos" as the four-character code Apple Events use.
    private static func code(_ text: String) -> FourCharCode {
        text.utf8.prefix(4).reduce(0) { $0 << 8 | FourCharCode($1) }
    }
}
