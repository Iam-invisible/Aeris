import Foundation

/// What the Activity Monitor window shows for one refresh: memory and CPU per tab and for the browser's
/// helper processes. Built from plain samples so the matching, summing and CPU maths are pure and tested.
public struct ActivityReport: Equatable, Sendable {
    /// Sorted by memory, largest first; rows with nil memory last; ties and nil rows by title.
    public var tabs: [ActivityRow]
    /// In this order: browser (always), networking, gpu, otherWebContent (each only if any process of that kind exists).
    public var system: [ActivityRow]
    /// The app plus every helper process, each counted once.
    public var totalMemory: UInt64
    /// False when the system doesn't tell us which process each tab uses, so tab rows have no numbers.
    public var perTabAvailable: Bool

    public init(tabs: [ActivityRow], system: [ActivityRow], totalMemory: UInt64, perTabAvailable: Bool) {
        self.tabs = tabs
        self.system = system
        self.totalMemory = totalMemory
        self.perTabAvailable = perTabAvailable
    }

    /// - helpers: the browser's own WebKit helper processes. Tabs are matched to `.webContent` helpers by pid. WebContent helpers no listed tab uses go into one `otherWebContent(count:)` row (memory and CPU summed). Several networking or GPU processes are summed into one row.
    /// - previousCPU: cpuNanoseconds by pid from the last sample; elapsed: seconds since then. cpuPercent = delta / (elapsed * 1e9) * 100 (may exceed 100 on several cores, as in Activity Monitor). nil if no previous value for the pid, elapsed <= 0, or the counter went backwards. A summed row's CPU is the sum over its pids that have a previous value (nil if none do).
    /// - A tab whose pid isn't among the webContent helpers gets nil memory and CPU. Asleep tabs: nil memory and CPU even if a pid was given.
    ///
    /// Helpers listed twice (same pid), or with the app's own pid, are counted once. Helpers of kind `.other`
    /// are added to the browser row, so the system rows and tab processes add up to `totalMemory`.
    public static func make(tabs: [ActivityTab], app: ProcessSample, helpers: [(sample: ProcessSample, kind: WebProcessKind)],
                            previousCPU: [Int32: UInt64], elapsed: TimeInterval, perTabAvailable: Bool) -> ActivityReport {
        func cpu(_ sample: ProcessSample) -> Double? {
            guard elapsed > 0, let previous = previousCPU[sample.pid], sample.cpuNanoseconds >= previous else { return nil }
            return Double(sample.cpuNanoseconds - previous) / (elapsed * 1e9) * 100
        }
        func summedCPU(_ samples: [ProcessSample]) -> Double? {
            let values = samples.compactMap(cpu)
            return values.isEmpty ? nil : values.reduce(0, +)
        }

        let unique = uniqueHelpers(app: app, helpers: helpers)
        var webContent: [Int32: ProcessSample] = [:]
        for helper in unique where helper.kind == .webContent { webContent[helper.sample.pid] = helper.sample }

        // Which awake tabs live in each WebContent process.
        func matchedPID(_ tab: ActivityTab) -> Int32? {
            guard !tab.isAsleep, let pid = tab.pid, webContent[pid] != nil else { return nil }
            return pid
        }
        var tabsPerPID: [Int32: Int] = [:]
        for tab in tabs { if let pid = matchedPID(tab) { tabsPerPID[pid, default: 0] += 1 } }

        let tabRows = tabs.map { tab -> ActivityRow in
            let row = ActivityRow(id: "tab:\(tab.id.uuidString)", kind: .tab(tab), memory: nil, cpuPercent: nil)
            guard let pid = matchedPID(tab), let sample = webContent[pid] else { return row }
            return ActivityRow(id: row.id, kind: row.kind, memory: sample.footprint, cpuPercent: cpu(sample),
                               sharedWith: (tabsPerPID[pid] ?? 1) - 1)
        }

        var system: [ActivityRow] = []
        let extras = unique.filter { $0.kind == .other }.map(\.sample)
        system.append(ActivityRow(id: "browser", kind: .browser,
                                  memory: ([app] + extras).reduce(0) { $0 + $1.footprint },
                                  cpuPercent: summedCPU([app] + extras)))
        for (kind, id, rowKind) in [(WebProcessKind.networking, "networking", ActivityRow.Kind.networking),
                                    (.gpu, "gpu", .gpu)] {
            let samples = unique.filter { $0.kind == kind }.map(\.sample)
            guard !samples.isEmpty else { continue }
            system.append(ActivityRow(id: id, kind: rowKind, memory: samples.reduce(0) { $0 + $1.footprint },
                                      cpuPercent: summedCPU(samples)))
        }
        let unused = unique.filter { $0.kind == .webContent && tabsPerPID[$0.sample.pid] == nil }.map(\.sample)
        if !unused.isEmpty {
            system.append(ActivityRow(id: "other", kind: .otherWebContent(count: unused.count),
                                      memory: unused.reduce(0) { $0 + $1.footprint }, cpuPercent: summedCPU(unused)))
        }

        let total = unique.reduce(app.footprint) { $0 + $1.sample.footprint }
        return ActivityReport(tabs: sorted(tabRows), system: system, totalMemory: total, perTabAvailable: perTabAvailable)
    }

    /// cpuNanoseconds by pid for app + helpers, to pass as `previousCPU` next time.
    public static func cpuTimes(app: ProcessSample, helpers: [(sample: ProcessSample, kind: WebProcessKind)]) -> [Int32: UInt64] {
        var times: [Int32: UInt64] = [app.pid: app.cpuNanoseconds]
        for helper in uniqueHelpers(app: app, helpers: helpers) { times[helper.sample.pid] = helper.sample.cpuNanoseconds }
        return times
    }

    private static func uniqueHelpers(app: ProcessSample, helpers: [(sample: ProcessSample, kind: WebProcessKind)])
        -> [(sample: ProcessSample, kind: WebProcessKind)] {
        var seen: Set<Int32> = [app.pid]
        return helpers.filter { seen.insert($0.sample.pid).inserted }
    }

    private static func sorted(_ rows: [ActivityRow]) -> [ActivityRow] {
        func title(_ row: ActivityRow) -> String {
            if case .tab(let tab) = row.kind { return tab.title }
            return ""
        }
        return rows.sorted { a, b in
            switch (a.memory, b.memory) {
            case let (x?, y?) where x != y: return x > y
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                let order = title(a).localizedStandardCompare(title(b))
                return order == .orderedSame ? a.id < b.id : order == .orderedAscending
            }
        }
    }
}
