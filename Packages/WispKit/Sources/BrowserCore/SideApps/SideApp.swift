import Foundation

/// A site docked in the side apps bar (WhatsApp, Discord, Gmail…): one click opens it in a panel beside the page,
/// without a tab.
///
/// Why: chat, mail and music are things people glance at all day. As tabs they get buried or archived; as web apps
/// they're another window. Opera's sidebar keeps them one click away, next to whatever you're reading.
public struct SideApp: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var url: URL
    public var name: String
    /// Loads the site's phone layout (with an iPhone user agent), which fits a narrow panel better for some
    /// sites (Instagram's messages, X).
    public var usesPhoneLayout: Bool

    public init(id: UUID = UUID(), url: URL, name: String, usesPhoneLayout: Bool = false) {
        self.id = id
        self.url = url
        self.name = name
        self.usesPhoneLayout = usesPhoneLayout
    }

    /// The host without "www.", lowercased: two apps on the same host are the same app.
    public var siteKey: String { SideApps.siteKey(for: url) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        url = try c.decode(URL.self, forKey: .url)
        name = try c.decode(String.self, forKey: .name)
        usesPhoneLayout = (try? c.decodeIfPresent(Bool.self, forKey: .usesPhoneLayout)) ?? false
    }
}

/// The side apps bar's settings: which apps, whether the bar shows, and how wide the panel is.
public struct SideAppSettings: Codable, Equatable, Sendable {
    public var apps: [SideApp] = []
    /// The thin bar of app icons at the window's edge. Off: side apps open only from the menu and command bar.
    public var showsBar = true
    /// The panel's width, set by dragging its edge. Always within `SideApps.panelWidthRange`.
    public var panelWidth: Double = SideApps.defaultPanelWidth
    /// Spotify's panel has a width of its own: its web player needs more room than a chat (`SideApps.spotifyWidthRange`).
    public var spotifyPanelWidth: Double = SideApps.defaultSpotifyWidth
    /// How many apps stay loaded (getting messages, keeping their place) after their panel closes.
    public var keepLoaded: Int = SideApps.defaultKeepLoaded

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SideAppSettings()
        // One app a newer build can't read is dropped, not the whole list.
        apps = ((try? c.decodeIfPresent([LossySideApp].self, forKey: .apps)) ?? []).compactMap(\.value)
        showsBar = (try? c.decodeIfPresent(Bool.self, forKey: .showsBar)) ?? d.showsBar
        panelWidth = SideApps.clampedPanelWidth((try? c.decodeIfPresent(Double.self, forKey: .panelWidth)) ?? d.panelWidth)
        keepLoaded = max(0, (try? c.decodeIfPresent(Int.self, forKey: .keepLoaded)) ?? d.keepLoaded)
        spotifyPanelWidth = SideApps.clampedSpotifyWidth(
            (try? c.decodeIfPresent(Double.self, forKey: .spotifyPanelWidth)) ?? d.spotifyPanelWidth)
    }

    /// The panel's width for this app.
    public func panelWidth(for app: SideApp?) -> Double {
        app.map(SideApps.keepsPlaying) == true ? spotifyPanelWidth : panelWidth
    }

    /// Saves a dragged width for this app, clamped to its range.
    public mutating func setPanelWidth(_ width: Double, for app: SideApp?) {
        if app.map(SideApps.keepsPlaying) == true {
            spotifyPanelWidth = SideApps.clampedSpotifyWidth(width)
        } else {
            panelWidth = SideApps.clampedPanelWidth(width)
        }
    }
}

private struct LossySideApp: Decodable {
    let value: SideApp?
    init(from decoder: Decoder) throws { value = try? SideApp(from: decoder) }
}

/// A ready-made side app offered when adding one.
public struct SideAppSuggestion: Equatable, Sendable, Identifiable {
    public let name: String
    public let url: URL
    public let usesPhoneLayout: Bool
    public var id: String { name }

    public var app: SideApp { SideApp(url: url, name: name, usesPhoneLayout: usesPhoneLayout) }
}

/// Pure rules for side apps: adding without duplicates, the suggestions, the panel's width and which loaded apps
/// to unload.
public enum SideApps {
    public static let defaultPanelWidth: Double = 400
    public static let panelWidthRange: ClosedRange<Double> = 320...720
    /// Three apps can sit loaded in the background (each is a web page, ~50–150 MB); the rest unload.
    public static let defaultKeepLoaded = 3

    /// Chat, mail, music and assistants: what people keep beside a page.
    public static let suggestions: [SideAppSuggestion] = [
        suggestion("WhatsApp", "https://web.whatsapp.com/"),
        suggestion("Messenger", "https://www.messenger.com/"),
        suggestion("Telegram", "https://web.telegram.org/a/"),
        suggestion("Discord", "https://discord.com/app"),
        suggestion("Slack", "https://app.slack.com/client"),
        suggestion("Instagram", "https://www.instagram.com/direct/inbox/", phone: true),
        suggestion("Gmail", "https://mail.google.com/"),
        suggestion("Calendar", "https://calendar.google.com/"),
        suggestion("Spotify", "https://open.spotify.com/"),
        suggestion("ChatGPT", "https://chatgpt.com/"),
        suggestion("Claude", "https://claude.ai/"),
    ]

    private static func suggestion(_ name: String, _ url: String, phone: Bool = false) -> SideAppSuggestion {
        SideAppSuggestion(name: name, url: URL(string: url)!, usesPhoneLayout: phone)
    }

    /// The host without "www.", lowercased ("" when there's none).
    public static func siteKey(for url: URL) -> String {
        var host = (url.host() ?? "").lowercased()
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    /// The app already docked for this address's host, if any.
    public static func app(for url: URL, in apps: [SideApp]) -> SideApp? {
        let key = siteKey(for: url)
        guard !key.isEmpty else { return nil }
        return apps.first { $0.siteKey == key }
    }

    /// Suggestions not docked yet.
    public static func remainingSuggestions(_ apps: [SideApp]) -> [SideAppSuggestion] {
        suggestions.filter { app(for: $0.url, in: apps) == nil }
    }

    /// Adds `app` at the end, unless its host is already docked (then that app is returned and nothing changes).
    /// Only http(s) addresses can be docked.
    @discardableResult
    public static func add(_ app: SideApp, to apps: inout [SideApp]) -> SideApp? {
        let scheme = app.url.scheme?.lowercased()
        guard scheme == "http" || scheme == "https", !app.siteKey.isEmpty else { return nil }
        if let existing = self.app(for: app.url, in: apps) { return existing }
        var app = app
        // Docking Spotify keeps the built-in one's id, so a web player that's already open stays the same page.
        if keepsPlaying(app) { app.id = spotify.id }
        apps.append(app)
        return app
    }

    /// Moves the app with `id` to just before `target` (or to the end when `target` is nil).
    public static func move(_ id: UUID, before target: UUID?, in apps: inout [SideApp]) {
        guard id != target, let from = apps.firstIndex(where: { $0.id == id }) else { return }
        let app = apps.remove(at: from)
        if let target, let to = apps.firstIndex(where: { $0.id == target }) {
            apps.insert(app, at: to)
        } else {
            apps.append(app)
        }
    }

    public static func clampedPanelWidth(_ width: Double) -> Double {
        guard width.isFinite else { return defaultPanelWidth }
        return min(max(width, panelWidthRange.lowerBound), panelWidthRange.upperBound)
    }

    // MARK: Spotify's panel

    /// Spotify's web player never lays out narrower than this (its page sets `min-width: 800px`); in a 400 pt panel
    /// it was cut off and scrolled sideways. Its phone layout is only an "Open App" page, so that's no way out.
    public static let spotifyLayoutWidth: Double = 800
    /// The smallest zoom Spotify's page is shown at: below it the text gets too small to read.
    public static let spotifyMinimumZoom: Double = 0.7
    public static let defaultSpotifyWidth: Double = 640
    /// From the width where the smallest zoom just fits Spotify's layout (560) up to its layout at full size and more.
    public static let spotifyWidthRange: ClosedRange<Double> = (spotifyLayoutWidth * spotifyMinimumZoom)...1000

    public static func clampedSpotifyWidth(_ width: Double) -> Double {
        guard width.isFinite else { return defaultSpotifyWidth }
        return min(max(width, spotifyWidthRange.lowerBound), spotifyWidthRange.upperBound)
    }

    /// The width range for this app's panel.
    public static func widthRange(for app: SideApp?) -> ClosedRange<Double> {
        app.map(keepsPlaying) == true ? spotifyWidthRange : panelWidthRange
    }

    /// The width a double-click on the panel's edge goes back to.
    public static func defaultWidth(for app: SideApp?) -> Double {
        app.map(keepsPlaying) == true ? defaultSpotifyWidth : defaultPanelWidth
    }

    /// How far to zoom the app's page out so its layout fits a panel this wide: Spotify's player is scaled to
    /// fit its 800 px layout (never below `spotifyMinimumZoom`); every other app, and Spotify's phone layout, is 1.
    public static func pageZoom(for app: SideApp, panelWidth: Double) -> Double {
        guard keepsPlaying(app), !app.usesPhoneLayout, panelWidth.isFinite, panelWidth > 0 else { return 1 }
        return min(1, max(spotifyMinimumZoom, panelWidth / spotifyLayoutWidth))
    }

    /// Which loaded apps to unload: `recent` lists loaded apps, most recently used first. The one on screen
    /// (`showing`) always stays, and so do the next ones up to `keep` in all.
    public static func appsToUnload(recent: [UUID], showing: UUID?, keep: Int) -> [UUID] {
        var kept = 0
        var unload: [UUID] = []
        for id in recent {
            if id == showing { continue }
            let room = max(keep - (showing == nil ? 0 : 1), 0)
            if kept < room { kept += 1 } else { unload.append(id) }
        }
        return unload
    }

    /// Safari on iPhone, for apps with `usesPhoneLayout`.
    /// Spotify's web player, which the mini player's Spotify button opens in the panel even when it isn't docked.
    /// A fixed id, so docking it later keeps the same loaded page.
    public static let spotify = SideApp(id: UUID(uuidString: "5B07F1A7-5DDE-4A99-9C1E-000000000001")!,
                                        url: URL(string: "https://open.spotify.com/")!, name: "Spotify")

    /// The Spotify app to open: the docked one if there is one, else the built-in one.
    public static func spotify(in apps: [SideApp]) -> SideApp {
        app(for: spotify.url, in: apps) ?? spotify
    }

    /// Music keeps playing after its panel closes: these apps never count against the "keep loaded" budget.
    public static func keepsPlaying(_ app: SideApp) -> Bool {
        app.siteKey == spotify.siteKey
    }

    public static let phoneUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
}
