import Foundation

/// A site you might want out of your history, for History's "Clean your soul": how often you went, and whether it's
/// ticked.
public struct SoulCandidate: Equatable, Identifiable, Sendable {
    /// The registrable site ("youtube.com").
    public let site: String
    public var visits: Int
    /// A well-known time sink, shown with a quiet hint.
    public var isTimeSink: Bool
    public var isPicked: Bool

    public var id: String { site }

    public init(site: String, visits: Int, isTimeSink: Bool, isPicked: Bool) {
        self.site = site
        self.visits = visits
        self.isTimeSink = isTimeSink
        self.isPicked = isPicked
    }
}

/// Which sites History's "Clean your soul" offers: the ones you visit most, merged by site, with the ones you picked
/// last time ticked again.
///
/// Why suggestions: the point is one click next time, so your picks are remembered (`CleanupSettings.soulSites`).
/// The time-sink list only adds a hint; nothing is ticked for you the first time.
public enum SoulSites {
    /// Sites people often spend more time on than they meant to.
    public static let timeSinks: Set<String> = [
        "youtube.com", "tiktok.com", "instagram.com", "reddit.com", "x.com", "twitter.com", "facebook.com",
        "twitch.tv", "netflix.com", "roblox.com", "9gag.com", "pinterest.com", "snapchat.com", "tumblr.com",
        "hulu.com", "disneyplus.com", "primevideo.com", "crunchyroll.com", "amazon.com", "ebay.com", "steampowered.com",
    ]

    /// Up to `limit` candidates from history's busiest hosts (`(host, visits)`), merged by site, most visited first.
    /// Remembered picks are ticked, and listed even if they're no longer in history's top hosts (with 0 visits,
    /// unless `counts` says otherwise).
    public static func candidates(hosts: [(host: String, visits: Int)], remembered: [String],
                                  counts: [String: Int] = [:], limit: Int = 24) -> [SoulCandidate] {
        var visits: [String: Int] = [:]
        var order: [String] = []
        for (host, count) in hosts {
            guard !host.isEmpty, !isLocal(host) else { continue }
            let site = LoginSite.site(forHost: host)
            if visits[site] == nil { order.append(site) }
            visits[site, default: 0] += count
        }
        let picked = Set(remembered)
        var result = order
            .map { SoulCandidate(site: $0, visits: visits[$0] ?? 0, isTimeSink: timeSinks.contains($0), isPicked: picked.contains($0)) }
            .sorted { $0.visits > $1.visits }
            .prefix(limit)
            .map { $0 }
        for site in remembered where !result.contains(where: { $0.site == site }) {
            result.insert(SoulCandidate(site: site, visits: counts[site] ?? 0, isTimeSink: timeSinks.contains(site),
                                        isPicked: true), at: 0)
        }
        return result
    }

    /// A site typed by hand ("https://www.YouTube.com/watch", "youtube.com"), as its registrable site, or nil.
    public static func site(fromTyped text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let host = URL(string: withScheme)?.host(percentEncoded: false), host.contains("."), !isLocal(host) else {
            return nil
        }
        return LoginSite.site(forHost: host)
    }

    /// Your own machine or network (`localhost`, `127.0.0.1`, `printer.local`): a dev server, not a site to hide.
    static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased()
        if host == "localhost" || host.contains(":") { return true }
        if [".localhost", ".local", ".test", ".internal"].contains(where: host.hasSuffix) { return true }
        return host.allSatisfy { $0.isNumber || $0 == "." }
    }
}
