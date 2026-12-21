import Foundation

/// How much memory Wisp promises to stay under, all its pages included. Off by default: tab sleep's idle timeout
/// and awake budget already keep most people comfortable; a budget is for people who want a hard number.
public enum MemoryBudget: String, Codable, CaseIterable, Sendable, Identifiable {
    case off, oneGB, twoGB, threeGB, fourGB, sixGB, eightGB

    public var id: String { rawValue }

    public var bytes: UInt64? {
        let gigabyte: UInt64 = 1_073_741_824
        switch self {
        case .off: return nil
        case .oneGB: return gigabyte
        case .twoGB: return 2 * gigabyte
        case .threeGB: return 3 * gigabyte
        case .fourGB: return 4 * gigabyte
        case .sixGB: return 6 * gigabyte
        case .eightGB: return 8 * gigabyte
        }
    }

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .oneGB: "1 GB"
        case .twoGB: "2 GB"
        case .threeGB: "3 GB"
        case .fourGB: "4 GB"
        case .sixGB: "6 GB"
        case .eightGB: "8 GB"
        }
    }

    /// The budgets that make sense on this Mac: at most half its memory (and always at least 1 GB).
    public static func choices(physicalMemory: UInt64) -> [MemoryBudget] {
        allCases.filter { budget in
            guard let bytes = budget.bytes else { return true }
            return bytes <= max(physicalMemory / 2, 1_073_741_824)
        }
    }
}

/// How full the budget is, for the sidebar gauge.
public enum MemoryGaugeLevel: Sendable, Equatable {
    /// Under three quarters.
    case comfortable
    /// Three quarters or more: the oldest tabs will sleep soon.
    case near
    /// Over: tabs are being put to sleep.
    case over
}

/// Keeps Wisp under its memory budget. Pure, so it's unit-tested; `TabSleepCoordinator` samples the real
/// footprint (Wisp plus its WebKit page processes) and sleeps what this chooses.
///
/// When over budget it frees down to `target` of the budget (so it doesn't hover at the line and sleep a tab
/// every minute), oldest background tab first. Tabs in view, loading or busy (audio, camera, unsent text) are
/// never chosen, and neither is a tab you left less than `TabSleepPolicy.gracePeriod` ago.
public enum MemoryBudgetPolicy {
    /// Free down to this fraction of the budget.
    public static let target = 0.85

    public static func level(used: UInt64, budget: UInt64) -> MemoryGaugeLevel {
        guard budget > 0 else { return .comfortable }
        let fraction = Double(used) / Double(budget)
        return fraction > 1 ? .over : fraction >= 0.75 ? .near : .comfortable
    }

    /// The gauge's fill, 0…1.
    public static func fraction(used: UInt64, budget: UInt64) -> Double {
        guard budget > 0 else { return 0 }
        return min(max(Double(used) / Double(budget), 0), 1)
    }

    /// Tabs to sleep now, oldest first, so the total drops under the target.
    /// - Parameters:
    ///   - footprints: what each tab's page process uses, when WebKit says. Tabs without one are counted at the
    ///     average of the rest (or `fallbackPerTab` when nothing is known).
    public static func tabsToSleep(_ candidates: [TabSleepCandidate], footprints: [UUID: UInt64], used: UInt64,
                                   budget: UInt64, now: Date, fallbackPerTab: UInt64 = 150_000_000,
                                   preferred: Set<UUID> = []) -> [UUID] {
        guard budget > 0, used > budget else { return [] }
        let goal = UInt64(Double(budget) * target)
        let known = footprints.values.filter { $0 > 0 }
        let average = known.isEmpty ? fallbackPerTab : known.reduce(0, +) / UInt64(known.count)
        var remaining = used
        var chosen: [UUID] = []
        let eligible = candidates
            .filter { !$0.isSelected && !$0.isLoading && !$0.isBusy }
            .filter { now.timeIntervalSince($0.lastActive) >= TabSleepPolicy.gracePeriod }
            .sorted {
                if preferred.contains($0.id) != preferred.contains($1.id) { return preferred.contains($0.id) }
                return $0.lastActive < $1.lastActive
            }
        for tab in eligible where remaining > goal {
            chosen.append(tab.id)
            let freed = footprints[tab.id].flatMap { $0 > 0 ? $0 : nil } ?? average
            remaining = remaining > freed ? remaining - freed : 0
        }
        return chosen
    }

    /// "1.4 of 2 GB", for the gauge's tooltip.
    public static func usageText(used: UInt64, budget: UInt64) -> String {
        let gigabyte = 1_073_741_824.0
        let usedGB = Double(used) / gigabyte
        let budgetGB = Double(budget) / gigabyte
        let usedText = usedGB < 1 ? "\(Int((Double(used) / 1_048_576).rounded())) MB"
            : String(format: "%.1f GB", usedGB)
        let budgetText = budgetGB.rounded() == budgetGB ? "\(Int(budgetGB)) GB" : String(format: "%.1f GB", budgetGB)
        return "\(usedText) of \(budgetText)"
    }
}
