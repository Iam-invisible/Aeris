import BrowserCore
import Foundation
import Observation

/// What the memory budget and battery saver show: the sidebar's memory gauge and today's battery estimate.
/// One per app, owned by `AppController` and filled in by `TabSleepCoordinator`. The gauge is only sampled
/// while a budget is set, so it costs nothing otherwise.
@MainActor
@Observable
final class PerformanceState {
    var lightweight = false
    var history = PerformanceHistory()
    var spaceBytes: [UUID: UInt64] = [:]
    var keepsHistory = false {
        didSet { if !keepsHistory { history = PerformanceHistory() } }
    }

    /// Wisp's memory, all its WebKit processes included, at the last sample (0 before the first).
    private(set) var memoryUsed: UInt64 = 0
    /// The budget in effect, or nil when it's off.
    private(set) var memoryBudget: UInt64?
    private(set) var batterySavings: BatterySavings

    @ObservationIgnored private let defaults: UserDefaults
    private static let savingsKey = "wisp.batterySavings.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        batterySavings = defaults.data(forKey: Self.savingsKey)
            .flatMap { try? JSONDecoder().decode(BatterySavings.self, from: $0) } ?? BatterySavings()
    }

    var gaugeLevel: MemoryGaugeLevel {
        memoryBudget.map { MemoryBudgetPolicy.level(used: memoryUsed, budget: $0) } ?? .comfortable
    }

    var gaugeFraction: Double {
        memoryBudget.map { MemoryBudgetPolicy.fraction(used: memoryUsed, budget: $0) } ?? 0
    }

    var gaugeText: String {
        guard let memoryBudget else { return "" }
        return MemoryBudgetPolicy.usageText(used: memoryUsed, budget: memoryBudget)
    }

    func updateMemory(used: UInt64, budget: UInt64?) {
        if memoryUsed != used { memoryUsed = used }
        if memoryBudget != budget { memoryBudget = budget }
    }

    func creditBattery(tabMinutes: Double) {
        guard tabMinutes > 0 else { return }
        batterySavings.credit(tabMinutes, on: .now)
        if let data = try? JSONEncoder().encode(batterySavings) { defaults.set(data, forKey: Self.savingsKey) }
    }
}
