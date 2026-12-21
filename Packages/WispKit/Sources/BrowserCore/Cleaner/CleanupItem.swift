import Foundation

/// One kind of thing Clean up can clear: what Wisp (and WebKit, for Wisp) keeps as you browse.
///
/// Why its own type: the page, the settings that remember your picks and the WebKit side all need the same list
/// in the same order with the same words. Pure data; `WebEngine` maps the first three to WebKit's data types.
public enum CleanupItem: String, CaseIterable, Codable, Sendable, Identifiable {
    case cache, cookies, siteData, history, downloads

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cache: "Cache"
        case .cookies: "Cookies"
        case .siteData: "Site data"
        case .history: "History"
        case .downloads: "Downloads list"
        }
    }

    public var subtitle: String {
        switch self {
        case .cache: "Images and files saved to load pages faster"
        case .cookies: "Keep you signed in. Clearing them signs you out"
        case .siteData: "Offline copies and settings sites store"
        case .history: "Pages you've visited, and their words"
        case .downloads: "Just the list. Your files stay where they are"
        }
    }

    /// An SF Symbol, drawn in ink.
    public var symbol: String {
        switch self {
        case .cache: "photo.stack"
        case .cookies: "person.crop.circle"
        case .siteData: "externaldrive"
        case .history: "clock"
        case .downloads: "arrow.down.circle"
        }
    }

    /// Kept in WebKit's website data stores (one per profile), rather than in Wisp's own files.
    public var isWebsiteData: Bool {
        switch self {
        case .cache, .cookies, .siteData: true
        case .history, .downloads: false
        }
    }

    /// Clearing it signs you out of sites, so the page asks first.
    public var signsOut: Bool { self == .cookies || self == .siteData }

    /// What a first-time cleaner picks: the things you'd never miss.
    public static let defaultSelection: Set<CleanupItem> = [.cache, .downloads]
}

/// How far back Clean up reaches.
public enum CleanupRange: String, CaseIterable, Codable, Sendable, Identifiable {
    case lastHour, today, lastWeek, allTime

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .lastHour: "Last hour"
        case .today: "Today"
        case .lastWeek: "Last 7 days"
        case .allTime: "All time"
        }
    }

    /// The earliest moment to clear from, or nil for everything.
    public func since(now: Date = .now, calendar: Calendar = .current) -> Date? {
        switch self {
        case .lastHour: now.addingTimeInterval(-3600)
        case .today: calendar.startOfDay(for: now)
        case .lastWeek: calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now))
        case .allTime: nil
        }
    }
}

/// What Clean up remembers between visits: your picks, the range, whether favorites stay signed in, and "Clean your
/// soul" (wholesome pages in place of cleared history, and the sites History's version removes).
public struct CleanupSettings: Codable, Equatable, Sendable {
    public var items: Set<CleanupItem> = CleanupItem.defaultSelection
    public var range: CleanupRange = .allTime
    /// Keep the cookies and site data of your favorites' sites, so cleaning doesn't sign you out of them.
    public var keepsFavorites = true
    /// "Clean your soul": when history is cleared, fill it back in with wholesome pages at the same times.
    public var cleansSoul = false
    /// Sites History's "Clean your soul" removes, remembered so next time is one click.
    public var soulSites: [String] = []
    /// Whether History's "Clean your soul" puts wholesome pages where those visits were (off: just forget them).
    public var soulSwapsInWholesome = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CleanupSettings()
        // An item a newer build added is skipped, not the whole set.
        items = Set((try? c.decodeIfPresent([String].self, forKey: .items))?.compactMap(CleanupItem.init(rawValue:))
            ?? d.items.map(\.rawValue).compactMap(CleanupItem.init(rawValue:)))
        range = (try? c.decodeIfPresent(CleanupRange.self, forKey: .range)) ?? d.range
        keepsFavorites = (try? c.decodeIfPresent(Bool.self, forKey: .keepsFavorites)) ?? d.keepsFavorites
        cleansSoul = (try? c.decodeIfPresent(Bool.self, forKey: .cleansSoul)) ?? d.cleansSoul
        soulSites = (try? c.decodeIfPresent([String].self, forKey: .soulSites)) ?? d.soulSites
        soulSwapsInWholesome = (try? c.decodeIfPresent(Bool.self, forKey: .soulSwapsInWholesome)) ?? d.soulSwapsInWholesome
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(CleanupItem.allCases.filter(items.contains).map(\.rawValue), forKey: .items)
        try c.encode(range, forKey: .range)
        try c.encode(keepsFavorites, forKey: .keepsFavorites)
        try c.encode(cleansSoul, forKey: .cleansSoul)
        try c.encode(soulSites, forKey: .soulSites)
        try c.encode(soulSwapsInWholesome, forKey: .soulSwapsInWholesome)
    }

    private enum CodingKeys: String, CodingKey {
        case items, range, keepsFavorites, cleansSoul, soulSites, soulSwapsInWholesome
    }
}
