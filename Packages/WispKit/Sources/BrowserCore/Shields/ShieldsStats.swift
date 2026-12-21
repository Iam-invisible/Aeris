import Foundation

/// Lifetime totals for Settings: how many requests Shields blocked, and which sites were blocked most.
/// Private windows don't count. Only site names and counts are kept, never the pages they were on.
public struct ShieldsStats: Codable, Equatable, Sendable {
    public private(set) var blocked = 0
    public private(set) var since: Date
    /// Blocked requests per site ("doubleclick.net"). Trimmed so it stays small.
    public private(set) var sites: [String: Int] = [:]
    /// Blocked requests per day ("2026-11-29"), for the weekly privacy card. Only the last few weeks are kept.
    public private(set) var days: [String: Int] = [:]

    private static let maxSites = 300
    private static let keptDays = 28

    public init(since: Date = .now) {
        self.since = since
    }

    private enum CodingKeys: String, CodingKey { case blocked, since, sites, days }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blocked = (try? c.decodeIfPresent(Int.self, forKey: .blocked)) ?? 0
        since = (try? c.decodeIfPresent(Date.self, forKey: .since)) ?? .now
        sites = (try? c.decodeIfPresent([String: Int].self, forKey: .sites)) ?? [:]
        days = (try? c.decodeIfPresent([String: Int].self, forKey: .days)) ?? [:]
    }

    public mutating func record(_ url: URL, at date: Date = .now, calendar: Calendar = .current) {
        blocked += 1
        let day = DayKey.key(for: date, calendar: calendar)
        days[day, default: 0] += 1
        if days.count > Self.keptDays {
            let keep = Set(DayKey.keys(endingAt: date, count: Self.keptDays, calendar: calendar))
            days = days.filter { keep.contains($0.key) }
        }
        guard let site = Self.site(for: url) else { return }
        sites[site, default: 0] += 1
        if sites.count > Self.maxSites {
            // Keep the busiest half; the long tail of one-off hosts isn't interesting.
            sites = Dictionary(uniqueKeysWithValues: topSites(Self.maxSites / 2).map { ($0.site, $0.count) })
        }
    }

    public func topSites(_ count: Int) -> [(site: String, count: Int)] {
        sites.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(count).map { (site: $0.key, count: $0.value) }
    }

    /// The last seven days, ending with `date`'s, for the weekly privacy card.
    public func week(endingAt date: Date = .now, calendar: Calendar = .current) -> PrivacyWeek {
        let keys = DayKey.keys(endingAt: date, count: 7, calendar: calendar)
        return PrivacyWeek(blocked: keys.reduce(0) { $0 + (days[$1] ?? 0) },
                           perDay: keys.reversed().map { days[$0] ?? 0 },
                           topSites: topSites(3).map(\.site))
    }

    /// The registrable part of a host, roughly ("ads.g.doubleclick.net" → "doubleclick.net",
    /// "x.bbc.co.uk" → "bbc.co.uk"), without shipping the public suffix list.
    public static func site(for url: URL) -> String? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        let labels = host.split(separator: ".")
        guard labels.count > 2, !host.allSatisfy({ $0.isNumber || $0 == "." }) else { return host }
        let secondLevel = labels[labels.count - 2]
        let countryCode = labels[labels.count - 1].count == 2
        let keep = countryCode && secondLevel.count <= 3 ? 3 : 2
        return labels.suffix(keep).joined(separator: ".")
    }
}

/// A week of Shields, for the shareable privacy card. Data and time saved are estimates from the number of
/// requests blocked (see DECISIONS.md "Weekly privacy card"), and the card says "about".
public struct PrivacyWeek: Equatable, Sendable {
    /// What a typical blocked ad or tracker request would have downloaded.
    public static let bytesPerRequest = 25_000
    /// What it would have added to page loads, roughly (requests overlap, so this is low on purpose).
    public static let secondsPerRequest = 0.02

    public var blocked: Int
    /// Blocked requests each day, oldest first (seven values).
    public var perDay: [Int]
    /// The most-blocked sites (all time).
    public var topSites: [String]

    public init(blocked: Int, perDay: [Int], topSites: [String]) {
        self.blocked = blocked
        self.perDay = perDay
        self.topSites = topSites
    }

    public var bytesSaved: Int64 { Int64(blocked) * Int64(Self.bytesPerRequest) }
    public var secondsSaved: Double { Double(blocked) * Self.secondsPerRequest }

    /// "About 4 minutes" / "About 40 seconds" / "Under a second".
    public var timeSavedText: String {
        let seconds = secondsSaved
        if seconds < 1 { return "Under a second" }
        if seconds < 90 { return "About \(Int(seconds.rounded())) seconds" }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 90 { return "About \(minutes) minutes" }
        let hours = (seconds / 3600 * 10).rounded() / 10
        return "About \(hours.formatted()) hours"
    }
}
