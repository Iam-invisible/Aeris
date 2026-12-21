import Foundation

/// Part of a page Wisp keeps an eye on: a price, a stock label, a "sold out" badge. You pick it on the page;
/// Wisp checks it every so often in a hidden page that's thrown away right after (no tab is kept open) and
/// sends a notification when the text changes.
public struct PageWatch: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var url: URL
    /// CSS selector of the picked element.
    public var selector: String
    /// The page's title when it was picked, for the notification and Settings.
    public var title: String
    /// The text last seen (normalized).
    public var lastValue: String
    public var created: Date
    public var lastChecked: Date
    /// When the text last changed, or nil if it hasn't since it was picked.
    public var lastChanged: Date?
    /// Checks in a row that couldn't find the element (the page changed, or was offline).
    public var failures: Int

    public init(id: UUID = UUID(), url: URL, selector: String, title: String, value: String, created: Date = .now) {
        self.id = id
        self.url = url
        self.selector = selector
        self.title = title
        lastValue = PageWatchText.normalized(value)
        self.created = created
        lastChecked = created
        lastChanged = nil
        failures = 0
    }

    /// The result of a check: the text found, or nil when the element (or the page) wasn't there.
    /// Returns the previous text when it changed, so the caller can say "was $12.99".
    public mutating func record(_ found: String?, at date: Date) -> String? {
        lastChecked = date
        guard let found else {
            failures += 1
            return nil
        }
        failures = 0
        let value = PageWatchText.normalized(found)
        guard !value.isEmpty, value != lastValue else { return nil }
        let previous = lastValue
        lastValue = value
        lastChanged = date
        return previous
    }

    /// Whether to show "Can't find this anymore" in Settings.
    public var isLost: Bool { failures >= PageWatchSchedule.lostAfter }
}

/// Cleans up a watched element's text so whitespace and layout noise don't count as a change.
public enum PageWatchText {
    public static let maxLength = 160

    public static func normalized(_ text: String) -> String {
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return collapsed.count > maxLength ? String(collapsed.prefix(maxLength)) + "…" : collapsed
    }

    /// The notification's body: "$12.99 → $10.99".
    public static func change(from old: String, to new: String) -> String {
        "\(short(old)) → \(short(new))"
    }

    private static func short(_ text: String) -> String {
        text.count > 60 ? String(text.prefix(60)) + "…" : text
    }
}

/// When watches are checked. Hourly is plenty for prices and stock, and cheap: one hidden page at a time.
public enum PageWatchSchedule {
    public static let interval: TimeInterval = 60 * 60
    /// At most this many watches, so background checks stay small.
    public static let maxWatches = 20
    /// After this many failed checks in a row, a watch is shown as lost (and checked only daily).
    public static let lostAfter = 3

    /// When a watch is next due: hourly, daily once it's lost.
    public static func nextCheck(for watch: PageWatch) -> Date {
        watch.lastChecked.addingTimeInterval(watch.isLost ? 24 * 60 * 60 : interval)
    }

    /// Watches due at `now`, the longest-waiting first.
    public static func due(_ watches: [PageWatch], now: Date) -> [UUID] {
        watches.filter { nextCheck(for: $0) <= now }
            .sorted { nextCheck(for: $0) < nextCheck(for: $1) }
            .map(\.id)
    }

    /// The soonest time any watch is due, or nil with none.
    public static func nextWake(_ watches: [PageWatch]) -> Date? {
        watches.map(nextCheck(for:)).min()
    }
}

/// The watches file (`watches.json`). Decoding skips entries a newer build can't read.
public struct PageWatchesFile: Codable, Equatable, Sendable {
    public var watches: [PageWatch]

    public init(watches: [PageWatch] = []) {
        self.watches = watches
    }

    private struct Lossy: Decodable {
        let value: PageWatch?
        init(from decoder: any Decoder) throws { value = try? PageWatch(from: decoder) }
    }

    private enum CodingKeys: String, CodingKey { case watches }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        watches = ((try? c.decodeIfPresent([Lossy].self, forKey: .watches)) ?? []).compactMap(\.value)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(watches, forKey: .watches)
    }
}
