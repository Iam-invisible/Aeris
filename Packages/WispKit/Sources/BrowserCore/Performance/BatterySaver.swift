import Foundation

/// What battery saver changes while the Mac runs on battery: background tabs sleep sooner and drop their
/// cached Back/Forward pages right away. (Autoplay is held back by the web engine.) Pure, so it's unit-tested.
public enum BatterySaverPolicy {
    /// On battery, a background tab sleeps after this long at most.
    public static let backgroundTimeout: TimeInterval = 5 * 60

    /// The idle timeout in effect: the user's, shortened on battery. Tab sleep set to Never stays never.
    public static func timeout(_ base: TimeInterval?, onBattery: Bool) -> TimeInterval? {
        guard let base else { return nil }
        return onBattery ? min(base, backgroundTimeout) : base
    }

    /// The memory pressure light sleep should act as if under: on battery, every background tab drops its
    /// cached pages (like a memory warning).
    public static func trimPressure(_ pressure: MemoryPressure, onBattery: Bool) -> MemoryPressure {
        onBattery && pressure == .normal ? .warning : pressure
    }

    /// Minutes a tab would still have stayed awake without battery saver: from now until the user's own
    /// timeout, at most an hour.
    public static func awakeMinutesAvoided(idle: TimeInterval, normalTimeout: TimeInterval?) -> Double {
        let limit = min(normalTimeout ?? 3600, 3600)
        return max(0, limit - idle) / 60
    }
}

/// Today's estimate of battery saved, for "About 6 minutes of battery saved today" in Settings ▸ Performance.
///
/// An estimate, and labelled as one: an awake background page draws roughly `wattsPerAwakeTab` (timers, ads,
/// trackers), and a MacBook browsing draws about `typicalWatts`, so each tab-minute avoided is worth
/// `wattsPerAwakeTab / typicalWatts` minutes of battery. See DECISIONS.md "Battery saver".
public struct BatterySavings: Codable, Equatable, Sendable {
    public static let wattsPerAwakeTab = 0.3
    public static let typicalWatts = 6.0

    public private(set) var day: String
    /// Minutes background tabs spent asleep that they'd otherwise have spent awake.
    public private(set) var tabMinutes: Double

    public init(day: String = "", tabMinutes: Double = 0) {
        self.day = day
        self.tabMinutes = tabMinutes
    }

    /// Adds minutes for `date`'s day, starting over on a new day.
    public mutating func credit(_ minutes: Double, on date: Date, calendar: Calendar = .current) {
        let today = DayKey.key(for: date, calendar: calendar)
        if day != today {
            day = today
            tabMinutes = 0
        }
        tabMinutes += max(0, minutes)
    }

    /// Battery minutes saved on `date`'s day (zero for another day).
    public func minutesSaved(on date: Date, calendar: Calendar = .current) -> Double {
        guard day == DayKey.key(for: date, calendar: calendar) else { return 0 }
        return tabMinutes * Self.wattsPerAwakeTab / Self.typicalWatts
    }

    /// "About 6 minutes of battery saved today", or nil under a minute.
    public func summary(on date: Date, calendar: Calendar = .current) -> String? {
        let minutes = Int(minutesSaved(on: date, calendar: calendar).rounded())
        guard minutes >= 1 else { return nil }
        return minutes == 1 ? "About 1 minute of battery saved today"
            : "About \(minutes) minutes of battery saved today"
    }
}

/// A calendar day as "2026-11-29", for counters that start over each day.
public enum DayKey {
    public static func key(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ value: Int, _ width: Int) -> String {
            let text = String(value)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(parts.year ?? 0, 4))-\(pad(parts.month ?? 0, 2))-\(pad(parts.day ?? 0, 2))"
    }

    /// The keys of the `count` days ending with `date`'s, newest first.
    public static func keys(endingAt date: Date, count: Int, calendar: Calendar = .current) -> [String] {
        (0..<max(count, 0)).compactMap { offset in
            calendar.date(byAdding: .day, value: -offset, to: date).map { key(for: $0, calendar: calendar) }
        }
    }
}
