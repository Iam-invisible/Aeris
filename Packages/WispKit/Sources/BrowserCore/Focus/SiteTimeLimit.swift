import Foundation

/// "youtube.com, 20 minutes a day." Part of Focus: when the day's time is used up, the page blows away and the
/// site shows a calm "That's your time for today" page until midnight (or until you take five more minutes).
public struct SiteTimeLimit: Codable, Equatable, Identifiable, Sendable {
    /// Host without "www." (`FocusBlocklist.normalizedSite`). Covers subdomains.
    public var site: String
    public var minutes: Int

    public var id: String { site }

    public init(site: String, minutes: Int) {
        self.site = site
        self.minutes = minutes
    }

    /// The minutes offered in Settings.
    public static let choices = [5, 10, 15, 20, 30, 45, 60, 90, 120]

    /// The limit that covers `url`, if any (the most specific site wins).
    public static func limit(for url: URL, in limits: [SiteTimeLimit]) -> SiteTimeLimit? {
        limits.filter { FocusBlocklist.isBlocked(url, sites: [$0.site]) }
            .max { $0.site.count < $1.site.count }
    }
}

/// Time spent on limited sites today. Only sites with a limit are counted, and only while their page is in
/// front in the window you're using; the counts start over each day and are never kept longer.
public struct SiteTimeLedger: Codable, Equatable, Sendable {
    public private(set) var day: String
    /// Seconds used per site today.
    public private(set) var seconds: [String: Double]
    /// Extra minutes taken today ("Five more minutes"), per site.
    public private(set) var extraMinutes: [String: Int]

    /// How much extra time "Five more minutes" gives.
    public static let snooze = 5

    public init(day: String = "", seconds: [String: Double] = [:], extraMinutes: [String: Int] = [:]) {
        self.day = day
        self.seconds = seconds
        self.extraMinutes = extraMinutes
    }

    private mutating func roll(to date: Date, calendar: Calendar) {
        let today = DayKey.key(for: date, calendar: calendar)
        guard day != today else { return }
        day = today
        seconds = [:]
        extraMinutes = [:]
    }

    /// Adds time on `site` and says whether that used up the day's allowance just now.
    @discardableResult
    public mutating func record(_ elapsed: TimeInterval, on limit: SiteTimeLimit, at date: Date,
                                calendar: Calendar = .current) -> Bool {
        roll(to: date, calendar: calendar)
        let before = isOver(limit, at: date, calendar: calendar)
        seconds[limit.site, default: 0] += max(0, min(elapsed, 120)) // a long gap (sleep) isn't screen time
        return !before && isOver(limit, at: date, calendar: calendar)
    }

    public mutating func takeMoreTime(on limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) {
        roll(to: date, calendar: calendar)
        extraMinutes[limit.site, default: 0] += Self.snooze
    }

    public func used(_ limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) -> TimeInterval {
        day == DayKey.key(for: date, calendar: calendar) ? seconds[limit.site] ?? 0 : 0
    }

    public func allowance(_ limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) -> TimeInterval {
        let extra = day == DayKey.key(for: date, calendar: calendar) ? extraMinutes[limit.site] ?? 0 : 0
        return TimeInterval(limit.minutes + extra) * 60
    }

    public func remaining(_ limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) -> TimeInterval {
        max(0, allowance(limit, at: date, calendar: calendar) - used(limit, at: date, calendar: calendar))
    }

    public func isOver(_ limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) -> Bool {
        remaining(limit, at: date, calendar: calendar) <= 0
    }

    /// "12 of 20 minutes today", for Settings.
    public func usageText(_ limit: SiteTimeLimit, at date: Date, calendar: Calendar = .current) -> String {
        let minutes = Int((used(limit, at: date, calendar: calendar) / 60).rounded(.down))
        let allowed = Int(allowance(limit, at: date, calendar: calendar) / 60)
        return "\(min(minutes, allowed)) of \(allowed) minutes today"
    }
}
