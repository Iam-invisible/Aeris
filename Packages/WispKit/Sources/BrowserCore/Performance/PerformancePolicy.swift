import Foundation

/// Conditions for spending resources early, and for temporarily reducing work on battery.
public enum PerformancePolicy {
    public static let lowCharge = 20
    public static let hoverDelay = Duration.milliseconds(650)

    public static func conserve(enabled: Bool, onBattery: Bool, charge: Int?, lowPower: Bool) -> Bool {
        enabled && (lowPower || (onBattery && charge.map { (0...lowCharge).contains($0) } == true))
    }

    public static func canPredict(enabled: Bool, prefetch: PrefetchLevel, conditions: SystemConditions,
                                  isPrivate: Bool, nearBudget: Bool) -> Bool {
        enabled && prefetch != .off && !isPrivate && !nearBudget && !conditions.onBattery
            && PrefetchPolicy.allowsPrerender(.fast, conditions)
    }

    /// A shared page process counts exactly once across Spaces, even when two tabs share a PID.
    public static func shares(pids: [UUID: Int32], bytes: [Int32: UInt64]) -> [UUID: UInt64] {
        var result: [UUID: UInt64] = [:]
        for (pid, tabs) in Dictionary(grouping: pids.keys, by: { pids[$0]! }) {
            guard let size = bytes[pid] else { continue }
            let count = UInt64(tabs.count)
            for (i, id) in tabs.enumerated() {
                result[id] = size / count + (UInt64(i) < size % count ? 1 : 0)
            }
        }
        return result
    }

    /// Only charge identifiable page processes against a Space. The global limit also covers Wisp and helpers.
    /// Spend the global allowance on visible Spaces first, then on more recently used pages.
    public static func sleepers(_ tabs: [TabSleepCandidate], spaces: [UUID: UUID], active: Set<UUID>,
                                footprints: [UUID: UInt64], limits: [UUID: UInt64], total: UInt64,
                                global: UInt64?, now: Date) -> [UUID] {
        var chosen: [UUID] = []
        for (space, limit) in limits {
            let group = tabs.filter { spaces[$0.id] == space && footprints[$0.id] != nil }
            let usage = group.reduce(UInt64.zero) { $0 + (footprints[$1.id] ?? 0) }
            chosen += MemoryBudgetPolicy.tabsToSleep(group, footprints: footprints, used: usage, budget: limit, now: now)
        }
        guard let global, total > global else { return chosen }
        let picked = Set(chosen)
        var remaining = total
        for id in chosen { remaining -= min(footprints[id] ?? 0, remaining) }
        let others = tabs.filter { !picked.contains($0.id) }
        let inactive = Set(others.compactMap { tab -> UUID? in
            guard let space = spaces[tab.id], !active.contains(space) else { return nil }
            return tab.id
        })
        chosen += MemoryBudgetPolicy.tabsToSleep(others, footprints: footprints, used: remaining,
                                                 budget: global, now: now, preferred: inactive)
        return chosen
    }
}
