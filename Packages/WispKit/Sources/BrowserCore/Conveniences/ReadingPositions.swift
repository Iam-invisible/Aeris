import Foundation

/// How far down a long page you read.
public struct ReadingPosition: Codable, Equatable, Sendable {
    /// 0…1 of the scrollable height (layout changes between visits, so a fraction travels better than pixels).
    public var fraction: Double
    public var title: String
    public var saved: Date

    public init(fraction: Double, title: String, saved: Date) {
        self.fraction = fraction
        self.title = title
        self.saved = saved
    }

    /// "40%", rounded to 5%.
    public var percentText: String { "\(Int((fraction * 20).rounded()) * 5)%" }
}

/// Reading positions for long pages, keyed by `PageKey`. Capped and pruned so it never grows past a small file.
///
/// Why only long pages and only the middle: a short page needs no help, a page you barely started is the same as
/// a new one, and a page you finished doesn't need "Continue from 98%".
public struct ReadingPositions: Codable, Equatable, Sendable {
    public static let maximumEntries = 300
    public static let lifetime: TimeInterval = 60 * 24 * 3600
    /// A page counts as long when it's at least this many screens tall.
    public static let longPageScreens = 3.0

    public private(set) var entries: [String: ReadingPosition] = [:]

    public init() {}

    /// Records where you are. `scrollY`, `scrollHeight` and `viewport` are the page's own numbers.
    /// Returns whether anything changed.
    @discardableResult
    public mutating func record(page: String, title: String, scrollY: Double, scrollHeight: Double, viewport: Double,
                                at date: Date) -> Bool {
        guard viewport > 0, scrollHeight >= viewport * Self.longPageScreens else { return false }
        let fraction = min(max(scrollY / max(scrollHeight - viewport, 1), 0), 1)
        let before = entries[page]
        if fraction < 0.05 || fraction > 0.95 {
            // Barely started, or finished: nothing to continue. A finished page forgets its old spot.
            if fraction > 0.95 { entries[page] = nil }
            return before != entries[page]
        }
        entries[page] = ReadingPosition(fraction: fraction, title: title, saved: date)
        if entries.count > Self.maximumEntries {
            let oldest = entries.sorted { $0.value.saved < $1.value.saved }.prefix(entries.count - Self.maximumEntries)
            for (key, _) in oldest { entries[key] = nil }
        }
        return true
    }

    /// Where to offer to continue on `page`, if anywhere.
    public func offer(for page: String, now: Date) -> ReadingPosition? {
        guard let position = entries[page], now.timeIntervalSince(position.saved) < Self.lifetime else { return nil }
        return position
    }

    public mutating func forget(_ page: String) { entries[page] = nil }

    @discardableResult
    public mutating func prune(now: Date) -> Bool {
        let before = entries.count
        entries = entries.filter { now.timeIntervalSince($0.value.saved) < Self.lifetime }
        return entries.count != before
    }

    public mutating func removeAll() { entries = [:] }
}
