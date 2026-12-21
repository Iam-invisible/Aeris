import BrowserCore
import Foundation
import Observation
import WebEngine
import WebKit

/// What the Activity Monitor window shows: every tab's memory and CPU, plus Wisp's own processes.
/// Samples every two seconds only while the window is open; nothing runs or is kept otherwise.
@MainActor
@Observable
final class ActivityMonitorModel {
    /// The tabs in every window, with their page process where known (AppController).
    @ObservationIgnored let tabs: () -> [ActivityTab]
    /// Brings a tab's window forward and selects it.
    @ObservationIgnored let show: (ActivityTab) -> Void
    @ObservationIgnored let sleep: (ActivityTab) async -> Void
    @ObservationIgnored let close: (ActivityTab) -> Void
    /// Sleeps every tab that isn't on screen and isn't busy.
    @ObservationIgnored let sleepBackgroundTabs: () async -> Void

    let performance: PerformanceState
    private(set) var impact = TabImpact()
    private(set) var live = PerformanceHistory()
    private(set) var sleepChange: String?
    @ObservationIgnored private var measuring = false
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var generation = 0

    private(set) var report: ActivityReport?
    /// True while "Sleep background tabs" runs.
    private(set) var isSleepingTabs = false

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var previousCPU: [Int32: UInt64] = [:]
    @ObservationIgnored private var previousTime: Date?

    init(performance: PerformanceState = PerformanceState(), tabs: @escaping () -> [ActivityTab], show: @escaping (ActivityTab) -> Void,
         sleep: @escaping (ActivityTab) async -> Void, close: @escaping (ActivityTab) -> Void,
         sleepBackgroundTabs: @escaping () async -> Void) {
        self.performance = performance
        self.tabs = tabs
        self.show = show
        self.sleep = sleep
        self.close = close
        self.sleepBackgroundTabs = sleepBackgroundTabs
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        generation += 1
        live = PerformanceHistory()
        impact = TabImpact()
        sleepChange = nil
        measuring = false
        report = nil
        previousCPU = [:]
        previousTime = nil
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let token = generation
        let tabs = tabs()
        let pagePIDs = Set(tabs.compactMap(\.pid))
        let perTab = WKWebView.canReportWebProcessID
        let sampled = await Task.detached(priority: .utility) {
            (app: ProcessSampler.sample(getpid()), helpers: ProcessSampler.helpers(pagePIDs: pagePIDs))
        }.value
        guard token == generation, !Task.isCancelled, let app = sampled.app else { return }
        let now = Date()
        let elapsed = previousTime.map { now.timeIntervalSince($0) } ?? 0
        report = ActivityReport.make(tabs: tabs, app: app, helpers: sampled.helpers.helpers, previousCPU: previousCPU,
                                     elapsed: elapsed, perTabAvailable: perTab)
        if let report {
            impact.record(report.tabs)
            live.record(.init(date: now, bytes: report.totalMemory, sleeping: tabs.filter(\.isAsleep).count,
                              background: tabs.filter { $0.hasPage && !$0.isVisible }.count))
        }
        previousCPU = ActivityReport.cpuTimes(app: app, helpers: sampled.helpers.helpers)
        previousTime = now
    }

    func sleepBackground() {
        guard !isSleepingTabs else { return }
        isSleepingTabs = true
        Task {
            await measureSleep { await sleepBackgroundTabs() }
            isSleepingTabs = false
        }
    }

    func sleepTab(_ tab: ActivityTab) {
        Task { await measureSleep { await sleep(tab) } }
    }

    /// Report the actual net change after WebKit has had time to release the process, including increases.
    private func measureSleep(_ action: () async -> Void) async {
        guard !measuring else { return }
        await refresh()
        guard let before = report?.totalMemory else { await action(); return }
        let previous = Set(tabs().filter(\.hasPage).map(\.id))
        let token = generation
        measuring = true
        sleepChange = "Measuring memory after sleep…"
        await action()
        try? await Task.sleep(for: .seconds(2))
        guard generation == token else { return }
        while refreshing && generation == token { try? await Task.sleep(for: .milliseconds(50)) }
        guard generation == token else { return }
        await refresh()
        guard generation == token, let after = report?.totalMemory else { return }
        measuring = false
        guard tabs().contains(where: { previous.contains($0.id) && $0.isAsleep }) else {
            sleepChange = "No tabs went to sleep."
            return
        }
        let amount = ActivityFormat.memory(max(before, after) - min(before, after))
        sleepChange = before == after ? "No change after sleep" :
            "After sleep · " + amount + (before > after ? " less memory" : " more memory")
    }

    func closeTab(_ tab: ActivityTab) {
        close(tab)
        Task { await refresh() }
    }
}
