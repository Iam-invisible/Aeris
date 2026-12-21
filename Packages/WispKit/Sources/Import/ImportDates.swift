import Foundation

/// Converts each browser's timestamp format to `Date`. Every browser picked a different epoch and unit,
/// and getting one wrong silently shifts history by centuries, so they live in one tested place.
enum ImportDates {
    /// Seconds between 1601-01-01 and 1970-01-01 (UTC). Chromium counts from 1601 like Windows FILETIME.
    static let secondsFrom1601To1970: Double = 11_644_473_600

    /// Chromium (`History.urls.last_visit_time`): microseconds since 1601-01-01 UTC.
    static func chromium(_ microseconds: Int64) -> Date {
        Date(timeIntervalSince1970: Double(microseconds) / 1_000_000 - secondsFrom1601To1970)
    }

    /// Firefox (`moz_places.last_visit_date`): microseconds since 1970-01-01 UTC.
    static func firefox(_ microseconds: Int64) -> Date {
        Date(timeIntervalSince1970: Double(microseconds) / 1_000_000)
    }

    /// Safari (`history_visits.visit_time`): seconds since 2001-01-01 UTC (Core Foundation's reference date).
    static func safari(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// Orion (`history_items.LAST_VISIT_TIME`): SQLite `CURRENT_TIMESTAMP` text, "YYYY-MM-DD HH:MM:SS" in UTC
    /// (optionally with fractional seconds).
    static func sqliteTimestamp(_ text: String) -> Date? {
        let parts = text.split(whereSeparator: { !$0.isNumber })
        guard parts.count >= 6,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              let hour = Int(parts[3]), let minute = Int(parts[4]), let second = Int(parts[5]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let date = calendar.date(from: components) else { return nil }
        if parts.count >= 7, let fraction = Double("0." + parts[6]) { return date.addingTimeInterval(fraction) }
        return date
    }
}
