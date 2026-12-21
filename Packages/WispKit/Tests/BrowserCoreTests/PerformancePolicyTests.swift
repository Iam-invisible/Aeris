import BrowserCore
import Foundation
import Testing

@Suite("Performance and battery")
struct PerformancePolicyTests {
    @Test func settingsMigration() throws {
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(!settings.predictiveWake)
        #expect(settings.automaticLightweight)
        #expect(!settings.performanceHistory)
        var oldSpace = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Space.home)) as? [String: Any])
        oldSpace.removeValue(forKey: "memoryBudget")
        var space = try JSONDecoder().decode(Space.self, from: JSONSerialization.data(withJSONObject: oldSpace))
        #expect(space.memoryBudget == .off)
        space.memoryBudget = .twoGB
        let restored = try JSONDecoder().decode(Space.self, from: JSONEncoder().encode(space))
        #expect(restored.memoryBudget == .twoGB)
    }

    @Test func lowPowerBoundary() {
        for percent in [0, 1, 20, 21, 100, -1] {
            #expect(PerformancePolicy.conserve(enabled: true, onBattery: true, charge: percent, lowPower: false)
                    == (0...20).contains(percent))
        }
        #expect(!PerformancePolicy.conserve(enabled: true, onBattery: false, charge: 5, lowPower: false))
        #expect(!PerformancePolicy.conserve(enabled: true, onBattery: true, charge: nil, lowPower: false))
        #expect(PerformancePolicy.conserve(enabled: true, onBattery: false, charge: nil, lowPower: true))
        #expect(!PerformancePolicy.conserve(enabled: false, onBattery: true, charge: 1, lowPower: true))
    }

    @Test func predictiveWakeRestrictions() {
        func allowed(_ c: SystemConditions = .init(), enabled: Bool = true, level: PrefetchLevel = .standard,
                     privacy: Bool = false, limited: Bool = false) -> Bool {
            PerformancePolicy.canPredict(enabled: enabled, prefetch: level, conditions: c, isPrivate: privacy, nearBudget: limited)
        }
        #expect(allowed())
        #expect(!allowed(enabled: false))
        #expect(!allowed(level: .off))
        #expect(!allowed(privacy: true))
        #expect(!allowed(limited: true))
        var saving = SystemConditions()
        saving.conservingPower = true
        #expect(!PrefetchPolicy.allowsPreconnect(.fast, saving))
        for c in [saving, .init(expensiveNetwork: true), .init(lowPowerMode: true), .init(memoryPressure: .warning),
                  .init(constrainedNetwork: true), .init(onBattery: true)] {
            #expect(!allowed(c))
        }
    }

    @Test func processAccountingAndPriority() {
        let now = Date.now
        let active = UUID(), other = UUID()
        let tabs: [TabSleepCandidate] = (1...6).map { (i: Int) in
            let last = now.addingTimeInterval(Double(i * 100 - 600))
            return TabSleepCandidate(id: UUID(), lastActive: last,
                              isSelected: i == 1, isLoading: i == 2, isBusy: i == 3)
        }
        let ids = tabs.map(\.id)
        let shared = PerformancePolicy.shares(pids: [ids[0]: 7, ids[1]: 7, ids[2]: 8], bytes: [7: 101])
        #expect(shared.values.reduce(0, +) == 101)
        #expect(shared[ids[2]] == nil)
        let spaces = Dictionary(uniqueKeysWithValues: ids.map { ($0, $0 == ids[3] ? active : other) })
        let footprints = Dictionary(uniqueKeysWithValues: ids.map { ($0, UInt64(100)) })
        func picks(_ limits: [UUID: UInt64], _ global: UInt64?) -> [UUID] {
            PerformancePolicy.sleepers(tabs, spaces: spaces, active: [active], footprints: footprints,
                                       limits: limits, total: 600, global: global, now: now)
        }
        #expect(picks([:], nil).isEmpty)
        #expect(picks([other: 499], nil) == [ids[4]])
        #expect(picks([active: 100], nil).isEmpty)
        #expect(picks([active: 90], nil) == [ids[3]])
        #expect(picks([:], 599) == [ids[4]])
        #expect(picks([other: 300], 450) == [ids[4], ids[3]])
    }

    @Test func trendIsBoundedAndDropsOutOfOrderSamples() {
        var history = PerformanceHistory()
        let now = Date.now
        for i in 0...120 {
            history.record(.init(date: now.addingTimeInterval(Double(i)), bytes: UInt64(i), sleeping: 1, background: 2))
        }
        history.record(.init(date: now, bytes: 0, sleeping: 2, background: 1))
        #expect(history.samples.count == 120)
        #expect(history.samples.first?.bytes == 1)
        #expect(history.samples.last?.bytes == 120)
    }

    @Test func impactUsesSustainedCPUAndClearsStaleReadings() {
        var impact = TabImpact()
        let tab = ActivityTab(id: UUID(), windowID: UUID(), title: "", host: nil, isPrivate: false,
                              isAsleep: false, isAudible: false, pid: 17)
        let row = ActivityRow(id: "test", kind: .tab(tab), memory: 1, cpuPercent: 30)
        impact.record([row, row])
        impact.record([row])
        #expect(impact.level(for: 17) == nil)
        impact.record([row])
        #expect(impact.level(for: 17) == .high)
        impact.record([])
        #expect(impact.level(for: 17) == nil)
    }

    @Test func asynchronousReadMaintainsCacheOrder() async {
        let cache = SleepSnapshotStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { cache.flush(); try? FileManager.default.removeItem(at: cache.directory) }
        let id = UUID()
        let bytes = Data([4, 2])
        cache.save(bytes, for: id)
        #expect(await cache.readAsync(for: id) == bytes)
        cache.remove(for: id)
        #expect(await cache.readAsync(for: id) == nil)
    }
}
