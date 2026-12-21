import Foundation

/// What a Touch ID lock covers: one Space (in every window), or all private windows together.
public enum LockKey: Hashable, Sendable {
    case space(UUID)
    case privateWindows
}

/// How long Wisp can be in the background before locked Spaces and private windows lock again. The Mac locking or
/// sleeping always locks them.
public enum RelockDelay: String, Codable, CaseIterable, Sendable, Identifiable {
    case immediately, oneMinute, fiveMinutes, fifteenMinutes, onlyWhenMacLocks

    public var id: String { rawValue }

    /// nil: only when the Mac locks or sleeps.
    public var seconds: TimeInterval? {
        switch self {
        case .immediately: 0
        case .oneMinute: 60
        case .fiveMinutes: 300
        case .fifteenMinutes: 900
        case .onlyWhenMacLocks: nil
        }
    }

    public var displayName: String {
        switch self {
        case .immediately: "As soon as you leave \(Brand.name)"
        case .oneMinute: "After 1 minute away"
        case .fiveMinutes: "After 5 minutes away"
        case .fifteenMinutes: "After 15 minutes away"
        case .onlyWhenMacLocks: "Only when your Mac locks"
        }
    }
}

/// The lock's settings. Which Spaces are locked is on each `Space` (`isLocked`).
public struct LockSettings: Codable, Equatable, Sendable {
    public var lockPrivateWindows = false
    public var relock = RelockDelay.fiveMinutes

    public init() {}

    private enum CodingKeys: String, CodingKey { case lockPrivateWindows, relock }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lockPrivateWindows = (try? c.decodeIfPresent(Bool.self, forKey: .lockPrivateWindows)) ?? false
        relock = (try? c.decodeIfPresent(RelockDelay.self, forKey: .relock)) ?? .fiveMinutes
    }
}

/// Which locks are open right now, and when they close again.
///
/// Why a value type: the rules (everything starts locked, time away counts from when Wisp stopped being the app in
/// front, the Mac locking closes everything) are easy to get subtly wrong, so they're kept apart from AppKit's
/// notifications and tested on their own. `Shell/Lock/AppLock` feeds it the events.
public struct AppLockState: Equatable, Sendable {
    /// Locks opened since Wisp started or last locked. Everything else is locked.
    public private(set) var unlocked: Set<LockKey> = []
    /// When Wisp stopped being the app in front, while it isn't.
    public private(set) var awaySince: Date?

    public init() {}

    public func isLocked(_ key: LockKey) -> Bool { !unlocked.contains(key) }

    public mutating func unlock(_ key: LockKey) { unlocked.insert(key) }

    /// The Mac locked or went to sleep, Wisp's delay ran out, or you chose Lock Now.
    public mutating func lockAll() { unlocked.removeAll() }

    /// Wisp stopped being the app in front. Returns true when that locks everything at once.
    public mutating func leftWisp(at date: Date, delay: RelockDelay) -> Bool {
        awaySince = date
        guard delay.seconds == 0, !unlocked.isEmpty else { return false }
        lockAll()
        return true
    }

    /// Wisp is in front again. Locks everything if it was away at least `delay` (a timer can be late or skipped
    /// while the Mac sleeps, so this checks too). Returns true when it locked.
    public mutating func cameBack(at date: Date, delay: RelockDelay) -> Bool {
        defer { awaySince = nil }
        guard let awaySince, let seconds = delay.seconds, date.timeIntervalSince(awaySince) >= seconds,
              !unlocked.isEmpty else { return false }
        lockAll()
        return true
    }
}
