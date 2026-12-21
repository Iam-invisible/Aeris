import Foundation

/// How long a focus session lasts. A few fixed choices (pomodoro-style) keep the menu short.
public enum FocusDuration: String, Codable, CaseIterable, Sendable, Identifiable {
    case minutes25, minutes50, minutes90, untilOff

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .minutes25: "25 minutes"
        case .minutes50: "50 minutes"
        case .minutes90: "90 minutes"
        case .untilOff: "Until I turn it off"
        }
    }

    /// The length in seconds, or nil when the session runs until it's turned off.
    public var seconds: TimeInterval? {
        switch self {
        case .minutes25: 25 * 60
        case .minutes50: 50 * 60
        case .minutes90: 90 * 60
        case .untilOff: nil
        }
    }
}

/// A running focus session: when it started and when it ends. Stored as two dates (not a timer) so it survives
/// relaunch and sleep, and so "is it still on?" is a pure question of the current time.
public struct FocusSession: Codable, Equatable, Sendable {
    public let started: Date
    /// When the session ends, or nil when it runs until turned off.
    public let ends: Date?

    public init(start: Date, duration: FocusDuration) {
        started = start
        ends = duration.seconds.map { start.addingTimeInterval($0) }
    }

    public init(started: Date, ends: Date?) {
        self.started = started
        self.ends = ends
    }

    /// Whether the session is on at `date`: after it started and before it ends.
    public func isActive(at date: Date) -> Bool {
        guard date >= started else { return false }
        guard let ends else { return true }
        return date < ends
    }

    /// Time left at `date`, never negative, or nil for a session without an end.
    public func remaining(at date: Date) -> TimeInterval? {
        ends.map { max(0, $0.timeIntervalSince(date)) }
    }

    /// A countdown label: "24:59", or "1:05:00" from an hour up. Partial seconds round up, so "0:00" only shows
    /// when time is really up.
    public static func countdownText(_ remaining: TimeInterval) -> String {
        let total = remaining.isFinite ? Int(max(0, remaining).rounded(.up)) : 0
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        func twoDigits(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        return hours > 0 ? "\(hours):\(twoDigits(minutes)):\(twoDigits(seconds))" : "\(minutes):\(twoDigits(seconds))"
    }
}
