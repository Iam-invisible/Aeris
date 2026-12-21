import Foundation

/// File names for captures: the page title plus a timestamp, the way macOS names its own screenshots,
/// with characters Finder doesn't allow taken out.
public enum ScreenshotFileName {
    /// "Wikipedia 2026-11-29 at 14.02.11". An empty title falls back to "Screenshot".
    public static func suggested(title: String, date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        func two(_ value: Int?) -> String { String(format: "%02d", value ?? 0) }
        let stamp = "\(parts.year ?? 0)-\(two(parts.month))-\(two(parts.day)) at \(two(parts.hour)).\(two(parts.minute)).\(two(parts.second))"
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(name.isEmpty ? "Screenshot" : name) \(stamp)"
    }

    /// A name that's safe to save with: no slashes or colons, not too long, never empty.
    public static func sanitized(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        let short = String(cleaned.prefix(200))
        return short.isEmpty ? "Screenshot" : short
    }
}
