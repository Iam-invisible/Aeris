import Foundation

/// How long a background tab may sit idle before it's put to sleep.
public enum TabSleepTimeout: String, Codable, CaseIterable, Sendable, Identifiable {
    case never, fiveMinutes, fifteenMinutes, thirtyMinutes, oneHour, twoHours

    public var id: String { rawValue }

    public var interval: TimeInterval? {
        switch self {
        case .never: nil
        case .fiveMinutes: 5 * 60
        case .fifteenMinutes: 15 * 60
        case .thirtyMinutes: 30 * 60
        case .oneHour: 60 * 60
        case .twoHours: 2 * 60 * 60
        }
    }

    public var displayName: String {
        switch self {
        case .never: "Never"
        case .fiveMinutes: "After 5 minutes"
        case .fifteenMinutes: "After 15 minutes"
        case .thirtyMinutes: "After 30 minutes"
        case .oneHour: "After 1 hour"
        case .twoHours: "After 2 hours"
        }
    }
}

/// What macOS says about memory right now (from a `DispatchSource` memory-pressure source).
public enum MemoryPressure: Sendable, Equatable {
    case normal, warning, critical
}

/// A background tab as the sleep policy sees it. Only tabs with a live web view are candidates.
public struct TabSleepCandidate: Sendable, Equatable {
    public var id: UUID
    public var lastActive: Date
    public var isSelected: Bool
    public var isLoading: Bool
    /// False for a tab whose page turned out to be busy (audio, camera, unsent text). It still uses memory,
    /// so it counts toward the awake budget, but it's never chosen.
    public var isBusy: Bool

    public init(id: UUID, lastActive: Date, isSelected: Bool, isLoading: Bool, isBusy: Bool = false) {
        self.id = id
        self.lastActive = lastActive
        self.isSelected = isSelected
        self.isLoading = isLoading
        self.isBusy = isBusy
    }
}

/// Decides which tabs should sleep. Pure, so it's unit-tested; the Shell asks each chosen tab's page
/// whether it's busy (audio, camera, unsaved form text) before actually sleeping it.
///
/// Three triggers, all "adaptive":
/// 1. **Idle timeout** (the user's setting).
/// 2. **Awake budget**: at most `maxAwakeBackgroundTabs` background tabs stay awake, scaled to the Mac's RAM.
///    Extra tabs sleep oldest first, but only after a short grace period so quick back-and-forth never reloads.
/// 3. **Memory pressure**: a warning shrinks the timeout to a quarter (5 minutes at most); critical sleeps every
///    background tab that has been idle for the grace period.
public enum TabSleepPolicy {
    /// Never sleep a tab that was in front less than this long ago (except at critical pressure, where it's shorter).
    public static let gracePeriod: TimeInterval = 60

    /// How many background tabs stay awake for a given amount of physical memory.
    ///
    /// Each awake tab keeps its whole page process (often 100–300 MB on real sites), while a sleeping tab costs a
    /// small snapshot on disk and wakes in about the time of a reload, faster now that pointing at it preconnects.
    /// So the budget is a handful of recent tabs, not "as many as fit".
    public static func awakeBudget(physicalMemory: UInt64) -> Int {
        let gigabytes = Double(physicalMemory) / 1_073_741_824
        switch gigabytes {
        case ..<12: return 4
        case ..<24: return 8
        default: return 12
        }
    }

    public static func effectiveTimeout(_ timeout: TabSleepTimeout, pressure: MemoryPressure) -> TimeInterval? {
        guard let base = timeout.interval else { return nil }
        switch pressure {
        case .normal: return base
        case .warning: return max(min(base / 4, 5 * 60), gracePeriod)
        case .critical: return 15
        }
    }

    /// Tabs to put to sleep now, oldest first. `onBattery` is battery saver: the timeout is 5 minutes at most.
    public static func tabsToSleep(_ candidates: [TabSleepCandidate], now: Date, timeout: TabSleepTimeout,
                                   pressure: MemoryPressure, maxAwakeBackgroundTabs: Int,
                                   onBattery: Bool = false) -> [UUID] {
        guard let limit = BatterySaverPolicy.timeout(effectiveTimeout(timeout, pressure: pressure),
                                                     onBattery: onBattery) else { return [] }
        let background = candidates
            .filter { !$0.isSelected }
            .sorted { $0.lastActive < $1.lastActive }
        var chosen: [UUID] = []
        var awake = background.count
        for tab in background where !tab.isLoading && !tab.isBusy {
            let idle = now.timeIntervalSince(tab.lastActive)
            let overTimeout = idle >= limit
            let overBudget = awake > maxAwakeBackgroundTabs && idle >= min(gracePeriod, limit)
            if overTimeout || overBudget {
                chosen.append(tab.id)
                awake -= 1
            }
        }
        return chosen
    }

    /// A background tab drops the pages WebKit keeps for instant Back/Forward (each can hold a whole extra page,
    /// often in its own suspended process) after this long out of view.
    public static let trimAfter: TimeInterval = 120

    /// Tabs whose Back/Forward cache to drop now: a "light sleep" that keeps the page itself running.
    ///
    /// Normally background tabs out of view for `trimAfter`; with a memory warning every background tab; when
    /// memory is critical every tab, the ones in view too (Back then reloads, which is cheap next to swapping).
    /// A loading tab is left alone so a page that's mid-navigation isn't disturbed.
    public static func tabsToTrim(_ candidates: [TabSleepCandidate], now: Date, pressure: MemoryPressure) -> [UUID] {
        candidates.filter { tab in
            guard !tab.isLoading else { return false }
            switch pressure {
            case .critical: return true
            case .warning: return !tab.isSelected
            case .normal: return !tab.isSelected && now.timeIntervalSince(tab.lastActive) >= trimAfter
            }
        }
        .map(\.id)
    }
}
