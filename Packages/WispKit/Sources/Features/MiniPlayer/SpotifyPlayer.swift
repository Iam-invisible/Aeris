import AppKit
import BrowserCore
import Observation
import WebKit

/// The Spotify mini player's state, shared by every window: what's playing, its cover and colors, and the
/// controls. One instance, made by AppController only while the feature is on.
///
/// Two sources, whichever is playing (or, when both are paused, the web player in Wisp):
/// - **Spotify's web player in a Wisp tab** (open.spotify.com), through `SpotifyWebBridge`: no permission,
///   the controls press the page's own buttons.
/// - **The Spotify app**: what's playing comes from its "playback changed" broadcast (no permission). Playing,
///   skipping and scrubbing need macOS's "control Spotify" permission, asked the first time you press a
///   control (never at launch). While playing, the position is checked every 15 seconds.
/// Between updates the position counts on by itself.
@MainActor @Observable
public final class SpotifyPlayer {
    public enum Access: Equatable {
        case unknown, granted, notAsked, denied
    }

    public enum Source: Equatable {
        case app, web
    }

    public private(set) var nowPlaying: NowPlaying?
    /// Where `nowPlaying` comes from.
    public private(set) var source: Source = .app
    /// The Spotify app is open.
    public private(set) var isRunning = false
    public private(set) var access: Access = .unknown
    /// The cover, about 300 pixels square.
    public private(set) var artwork: NSImage?
    /// A few colors from the cover, vivid first (empty until the cover is in).
    public private(set) var palette: [PaletteColor] = []
    /// A control was pressed but macOS says no: the player shows how to allow it.
    public private(set) var showsAccessHint = false

    /// Show the player only when there's a song, from either source. An open Spotify app that Wisp isn't allowed
    /// to read yet is offered once in Settings (`canConnect`), not as a card in the sidebar.
    public var isShown: Bool { nowPlaying != nil }

    /// The Spotify app is open and macOS hasn't been asked yet whether Wisp may read and control it.
    public var canConnect: Bool { isRunning && access == .notAsked }

    /// Brings the tab or side panel with this web player to the front (set by the app).
    @ObservationIgnored public var revealWebPlayer: ((WKWebView) -> Void)?
    /// Opens Spotify's web player in a window's side panel, at this page if there is one (set by the app).
    /// Returns false when there's no window to show it in.
    @ObservationIgnored public var openWebPlayer: ((URL?) -> Bool)?

    @ObservationIgnored private var appSong: NowPlaying?
    @ObservationIgnored private var webSong: NowPlaying?
    @ObservationIgnored private weak var webView: WKWebView?
    @ObservationIgnored private var broadcast: BroadcastObserver?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTrackID: String?
    @ObservationIgnored private lazy var session = URLSession(configuration: .ephemeral)

    public init() {}

    // MARK: Lifecycle

    public func start() {
        guard broadcast == nil else { return }
        broadcast = BroadcastObserver { [weak self] info in self?.received(info) }
        let center = NSWorkspace.shared.notificationCenter
        for (name, running) in [(NSWorkspace.didLaunchApplicationNotification, true),
                                (NSWorkspace.didTerminateApplicationNotification, false)] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == SpotifyBroadcast.bundleID else { return }
                MainActor.assumeIsolated { self?.spotifyRunningChanged(running) }
            })
        }
        isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: SpotifyBroadcast.bundleID).isEmpty
        if isRunning { refresh() }
    }

    public func stop() {
        broadcast?.invalidate()
        broadcast = nil
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers = []
        syncTask?.cancel()
        artworkTask?.cancel()
        appSong = nil
        webSong = nil
        webView = nil
        isRunning = false
        choose()
    }

    private func spotifyRunningChanged(_ running: Bool) {
        isRunning = running
        if running {
            // Spotify answers scripting a moment after it opens.
            Task {
                try? await Task.sleep(for: .seconds(2))
                refresh()
            }
        } else {
            appSong = nil
            showsAccessHint = false
            choose()
        }
    }

    /// Asks the Spotify app for everything, if Wisp may (otherwise waits for the next broadcast).
    private func refresh() {
        Task {
            let access = await Task.detached { SpotifyScripting.access(asking: false) }.value
            apply(access)
            guard access == .granted else { return }
            if let snapshot = await Task.detached(operation: { SpotifyScripting.snapshot() }).value {
                apply(snapshot)
            }
        }
    }

    private func apply(_ scripting: SpotifyScripting.Access) {
        switch scripting {
        case .granted: access = .granted
        case .denied: access = .denied
        case .notAsked: access = .notAsked
        case .notRunning: break
        }
        if access != .denied { showsAccessHint = false }
    }

    // MARK: Updates

    /// The Spotify app's broadcast.
    private func received(_ info: [AnyHashable: Any]) {
        isRunning = true
        let previous = appSong
        appSong = SpotifyBroadcast.nowPlaying(from: info, previous: previous)
        // The broadcast has no cover address or switches; scripting fills them in when allowed.
        if let appSong, appSong.trackID != previous?.trackID, access == .granted || access == .unknown { refresh() }
        choose()
    }

    private func apply(_ snapshot: SpotifyScripting.Snapshot) {
        appSong = NowPlaying(trackID: snapshot.trackID, title: snapshot.title, artist: snapshot.artist,
                             album: snapshot.album, duration: snapshot.duration, artworkURL: snapshot.artworkURL,
                             state: snapshot.state, position: snapshot.position, positionDate: .now,
                             shuffling: snapshot.shuffling, repeating: snapshot.repeating)
        choose()
    }

    /// A report from Spotify's web player in a tab (`SpotifyWebBridge`).
    func receivedWeb(_ body: [String: Any], from webView: WKWebView) {
        // Another tab's player only takes over while it plays.
        if let current = self.webView, current !== webView, webSong?.isPlaying == true, body["playing"] as? Bool != true {
            return
        }
        let song = SpotifyWebReport.nowPlaying(from: body, previous: self.webView === webView ? webSong : nil)
        if song == nil, self.webView !== webView { return }
        webSong = song
        self.webView = song == nil ? nil : webView
        choose()
    }

    /// The tab's page went away (closed, put to sleep): forget its player.
    public func forget(_ webView: WKWebView) {
        guard self.webView === webView else { return }
        webSong = nil
        self.webView = nil
        choose()
    }

    /// Shows whichever source is playing; with both paused, the web player in Wisp.
    private func choose() {
        let pick: (NowPlaying?, Source)
        if let webSong, webSong.isPlaying || !(appSong?.isPlaying ?? false) {
            pick = (webSong, .web)
        } else {
            pick = (appSong, .app)
        }
        if source != pick.1 { source = pick.1 }
        if nowPlaying != pick.0 { nowPlaying = pick.0 }
        if let song = pick.0 {
            loadArtwork(for: song)
        } else {
            artworkTask?.cancel()
            artwork = nil
            palette = []
            artworkTrackID = nil
        }
        keepInSync()
    }

    /// Shows `song` at once (before the source confirms it).
    private func show(_ song: NowPlaying) {
        switch source {
        case .app: appSong = song
        case .web: webSong = song
        }
        nowPlaying = song
    }

    /// While the app plays and Wisp may ask it, checks the position now and then (a scrub in Spotify itself
    /// sends no broadcast). The web player reports jumps itself.
    private func keepInSync() {
        guard source == .app, access == .granted, nowPlaying?.isPlaying == true else {
            syncTask?.cancel()
            syncTask = nil
            return
        }
        guard syncTask == nil else { return }
        syncTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { return }
                guard let (position, state) = await Task.detached(operation: { SpotifyScripting.position() }).value,
                      var song = appSong else { continue }
                song.position = position
                song.positionDate = .now
                song.state = state
                appSong = song
                if source == .app { nowPlaying = song }
                if !song.isPlaying { break }
            }
            syncTask = nil
        }
    }

    // MARK: Controls

    public func playPause() {
        guard var song = nowPlaying else { return connect() }
        song = song.seeking(to: song.position(at: .now))
        song.state = song.isPlaying ? .paused : .playing
        let command: SpotifyScripting.Command = song.isPlaying ? .play : .pause
        run(optimistic: song, web: .playPause) { SpotifyScripting.perform(command) }
    }

    public func next() {
        run(web: .next) { SpotifyScripting.perform(.next) }
    }

    /// Like Spotify's own button: back to the start of the song, or to the one before when near its start.
    public func previous() {
        run(web: .previous) { SpotifyScripting.perform(.previous) }
    }

    public func seek(toFraction fraction: Double) {
        guard let song = nowPlaying, song.duration > 0 else { return }
        let clamped = min(max(0, fraction), 1)
        let seconds = song.duration * clamped
        if source == .web, let webView {
            show(song.seeking(to: seconds))
            Task { await SpotifyWebBridge.seek(toFraction: clamped, in: webView) }
            return
        }
        run(optimistic: song.seeking(to: seconds)) { SpotifyScripting.setPosition(seconds) }
    }

    public func toggleShuffle() {
        guard var song = nowPlaying else { return }
        let on = !(song.shuffling ?? false)
        song.shuffling = on
        run(optimistic: song, web: .shuffle) { SpotifyScripting.setShuffling(on) }
    }

    public func toggleRepeat() {
        guard var song = nowPlaying else { return }
        let on = !(song.repeating ?? false)
        song.repeating = on
        run(optimistic: song, web: .`repeat`) { SpotifyScripting.setRepeating(on) }
    }

    /// Asks for the "control Spotify" permission (macOS shows its prompt), then shows what's playing.
    public func connect() {
        Task {
            guard await ensureAccess() else { return }
            refresh()
        }
    }

    /// Brings up Spotify: the web player where it's already playing (its tab or panel), else Spotify's web player
    /// in the side panel at this song. The Spotify app only when there's no window for the panel.
    public func openSpotify() {
        if source == .web, let webView, let revealWebPlayer {
            revealWebPlayer(webView)
            return
        }
        let song = nowPlaying.flatMap { $0.isAd ? nil : $0.webPlayerURL }
        if let openWebPlayer, openWebPlayer(song) { return }
        if let url = nowPlaying?.spotifyURL, url.scheme == "spotify", !(nowPlaying?.isAd ?? true) {
            // Opens the song's page in Spotify (and brings Spotify forward).
            NSWorkspace.shared.open(url)
        } else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: SpotifyBroadcast.bundleID) {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// What clicking the cover does, in words.
    public var openHelp: String { source == .web ? "Show Spotify" : "Open Spotify's web player" }

    /// System Settings ▸ Privacy & Security ▸ Automation, where the permission can be turned on again.
    public func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Shows `optimistic` at once, then presses the web player's button, or (for the app) does `work` once
    /// allowed. The source's next report confirms or corrects it.
    private func run(optimistic: NowPlaying? = nil, web command: SpotifyWebBridge.Command? = nil,
                     _ work: @escaping @Sendable () -> Void) {
        if source == .web {
            guard let webView, let command else { return }
            if let optimistic { show(optimistic) }
            Task { await SpotifyWebBridge.perform(command, in: webView) }
            return
        }
        let allowed = access == .granted
        if allowed, let optimistic { show(optimistic) }
        Task {
            guard await ensureAccess() else { return }
            if !allowed, let optimistic, source == .app { show(optimistic) }
            await Task.detached(operation: work).value
            keepInSync()
        }
    }

    private func ensureAccess() async -> Bool {
        if access != .granted {
            apply(await Task.detached { SpotifyScripting.access(asking: true) }.value)
        }
        showsAccessHint = access == .denied
        return access == .granted
    }

    // MARK: Cover

    private func loadArtwork(for song: NowPlaying) {
        guard song.trackID != artworkTrackID || (artwork == nil && artworkTask == nil) else { return }
        artworkTask?.cancel()
        artworkTrackID = song.trackID
        if song.isAd {
            artwork = nil
            palette = []
            artworkTask = nil
            return
        }
        let known = song.artworkURL
        let trackID = song.trackID
        let session = session
        artworkTask = Task {
            let loaded = await CoverLoader.load(trackID: trackID, known: known, session: session)
            guard !Task.isCancelled, artworkTrackID == trackID else { return }
            artworkTask = nil
            guard let loaded else { return }
            artwork = NSImage(cgImage: loaded.image, size: NSSize(width: loaded.image.width, height: loaded.image.height))
            palette = loaded.palette
        }
    }
}

/// Receives Spotify's broadcast. Asks to be told right away even while Wisp is in the background, so the
/// player is current when you come back.
@MainActor
private final class BroadcastObserver: NSObject {
    private let onChange: @MainActor ([AnyHashable: Any]) -> Void

    init(onChange: @escaping @MainActor ([AnyHashable: Any]) -> Void) {
        self.onChange = onChange
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed(_:)),
                                                            name: Notification.Name(SpotifyBroadcast.name), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
    }

    func invalidate() {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    @objc private func changed(_ notification: Notification) {
        // Distributed notifications are delivered on the main thread's run loop, where this was registered
        // (Swift checks that it really is the main thread when this is called).
        onChange(notification.userInfo ?? [:])
    }
}
