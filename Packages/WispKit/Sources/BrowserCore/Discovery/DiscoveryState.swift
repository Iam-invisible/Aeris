import Foundation

/// What Wisp remembers about helping people find tools: which tools they've used, which suggestions and hints
/// they dismissed, and when each was last shown.
///
/// Why: suggestions and first-use hints must stay calm. Once you've used a tool or said "not now" for good,
/// Wisp never brings it up again, and it never shows more than a few suggestions a day. Keeping that in one
/// small value makes the rules pure and testable.
///
/// Persistence (for the Shell to wire up): store it as one value in `BrowserSettings` (like `study`), so it
/// rides along with the settings file; it's a few hundred bytes at most. It's not per Space or per window.
/// Private windows should read it but not record anything.
public struct DiscoveryState: Codable, Equatable, Sendable {
    /// Tools the user has opened at least once, from anywhere.
    public var used: Set<WispTool>
    /// Suggestion and hint IDs dismissed for good.
    public var dismissed: Set<String>
    /// When each suggestion or hint ID was last shown.
    public var lastShown: [String: Date]
    /// The day (`DayKey`) `shownCount` counts, and how many suggestions were shown that day.
    public var shownDay: String?
    public var shownCount: Int
    /// When Wisp first recorded a launch, and how many launches since.
    public var firstLaunch: Date?
    public var launches: Int

    public init(used: Set<WispTool> = [], dismissed: Set<String> = [], lastShown: [String: Date] = [:],
                shownDay: String? = nil, shownCount: Int = 0, firstLaunch: Date? = nil, launches: Int = 0) {
        self.used = used
        self.dismissed = dismissed
        self.lastShown = lastShown
        self.shownDay = shownDay
        self.shownCount = shownCount
        self.firstLaunch = firstLaunch
        self.launches = launches
    }

    public mutating func markUsed(_ tool: WispTool) {
        used.insert(tool)
    }

    /// Never show this suggestion or hint again.
    public mutating func dismiss(_ id: String) {
        dismissed.insert(id)
    }

    /// Records that a suggestion or hint was shown. Suggestions (IDs starting "suggest.") count toward the day's cap.
    public mutating func markShown(_ id: String, at date: Date, calendar: Calendar = .current) {
        lastShown[id] = date
        guard id.hasPrefix(ToolSuggestion.idPrefix) else { return }
        let today = DayKey.key(for: date, calendar: calendar)
        if shownDay != today {
            shownDay = today
            shownCount = 0
        }
        shownCount += 1
    }

    /// Suggestions shown on `date`'s day.
    public func suggestionsShown(on date: Date, calendar: Calendar = .current) -> Int {
        shownDay == DayKey.key(for: date, calendar: calendar) ? shownCount : 0
    }

    public mutating func markLaunch(at date: Date) {
        if firstLaunch == nil { firstLaunch = date }
        launches += 1
    }

    /// Whole days since the first recorded launch (0 on the first day).
    public func daysSinceFirstLaunch(at date: Date, calendar: Calendar = .current) -> Int {
        guard let firstLaunch else { return 0 }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: firstLaunch),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        return max(0, days)
    }

    // MARK: - Codable (lossy: unknown tools from a newer or older Wisp are skipped)

    private enum CodingKeys: String, CodingKey {
        case used, dismissed, lastShown, shownDay, shownCount, firstLaunch, launches
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let usedNames = (try? c.decodeIfPresent([String].self, forKey: .used)) ?? []
        used = Set(usedNames.compactMap(WispTool.init(rawValue:)))
        dismissed = (try? c.decodeIfPresent(Set<String>.self, forKey: .dismissed)) ?? []
        lastShown = (try? c.decodeIfPresent([String: Date].self, forKey: .lastShown)) ?? [:]
        shownDay = try? c.decodeIfPresent(String.self, forKey: .shownDay)
        shownCount = (try? c.decodeIfPresent(Int.self, forKey: .shownCount)) ?? 0
        firstLaunch = try? c.decodeIfPresent(Date.self, forKey: .firstLaunch)
        launches = (try? c.decodeIfPresent(Int.self, forKey: .launches)) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(used.map(\.rawValue).sorted(), forKey: .used)
        try c.encode(dismissed.sorted(), forKey: .dismissed)
        try c.encode(lastShown, forKey: .lastShown)
        try c.encodeIfPresent(shownDay, forKey: .shownDay)
        try c.encode(shownCount, forKey: .shownCount)
        try c.encodeIfPresent(firstLaunch, forKey: .firstLaunch)
        try c.encode(launches, forKey: .launches)
    }
}
