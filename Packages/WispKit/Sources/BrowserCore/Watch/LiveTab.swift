import Foundation

/// A pinned reading. Reuses Page Watch's selector and short text without enabling notifications.
public struct LiveTab: Identifiable, Codable, Equatable, Sendable {
    public var reading: PageWatch
    public var id: UUID { reading.id }
    public var paused = false
    public private(set) var lastFetch: Date?

    public init(url: URL, title: String, selector: String, text: String, now: Date = .now) {
        reading = PageWatch(url: url, selector: selector, title: title, value: text, created: now)
        lastFetch = now
    }

    /// A live DOM read is cheap. With the source closed we limit real page loads, including retries.
    public func due(open: Bool, now: Date) -> Bool {
        guard !paused else { return false }
        if open { return now.timeIntervalSince(reading.lastChecked) >= 4 }
        return lastFetch.map { now.timeIntervalSince($0) >= (reading.isLost ? 1800 : 300) } ?? true
    }

    public mutating func update(_ value: String?, fetched: Bool, now: Date = .now) {
        if fetched { lastFetch = now }
        let text = PageWatchText.normalized(value ?? "")
        _ = reading.record(text.isEmpty ? nil : text, at: now)
    }
}
