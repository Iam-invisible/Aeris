import BrowserCore
import Darwin
import Foundation
import WebEngine

/// Puts idle background tabs to sleep (first lightly, dropping cached Back/Forward pages), and archives
/// long-unused ones, across all windows. Also keeps Wisp under its memory budget and applies battery saver.
/// One per app, owned by `AppController`.
///
/// Costs almost nothing: a once-a-minute check (with generous timer tolerance so macOS can coalesce it)
/// and an immediate pass when `SystemMonitor` reports memory pressure. The decisions
/// themselves live in `BrowserCore.TabSleepPolicy`.
@MainActor
final class TabSleepCoordinator {
    private let settings: SettingsStore
    private let windows: () -> [BrowserWindowModel]
    /// Testing hook: `defaults write com.wisp.browser WispDebugTabSleepBudget -int 1` makes tabs sleep
    /// after the 60-second grace period instead of waiting for the timeout. Unset in normal use.
    private let awakeBudget: Int = {
        let override = UserDefaults.standard.integer(forKey: "WispDebugTabSleepBudget")
        return override > 0 ? override : TabSleepPolicy.awakeBudget(physicalMemory: ProcessInfo.processInfo.physicalMemory)
    }()
    private let monitor: SystemMonitor
    /// The sidebar's gauge and the battery estimate.
    let performance: PerformanceState
    private var isCheckingBudget = false
    private var loop: Task<Void, Never>?
    private var isRunningPass = false
    private var isArchiving = false
    /// How many tabs had a sleep snapshot on disk at the last pass, so snapshots of tabs closed while asleep are
    /// cleared once (when the count drops) instead of listing the folder every minute.
    private var storedSnapshots = 0
    /// Receives what auto-archive closed (for Archived Tabs).
    var onArchive: (([ArchivedTab]) -> Void)?

    init(settings: SettingsStore, monitor: SystemMonitor, performance: PerformanceState,
         windows: @escaping () -> [BrowserWindowModel]) {
        self.settings = settings
        self.monitor = monitor
        self.performance = performance
        self.windows = windows
    }

    /// Battery saver is on and the Mac is unplugged.
    private var savesBattery: Bool {
        performance.lightweight || (settings.settings.batterySaver && monitor.conditions.onBattery)
    }

    func start() {
        guard loop == nil else { return }
        // No tab is asleep with a snapshot at launch; anything left is from the last run.
        SleepSnapshotStore.shared.removeAll()
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60), tolerance: .seconds(20))
                await self?.runPass()
                await self?.runBudgetPass()
                await self?.runArchivePass()
            }
        }
    }

    /// Closes tabs unused for longer than the auto-archive setting (never pinned tabs, a Space's selected
    /// tab, or a page that's busy) and hands them to Archived Tabs.
    func runArchivePass() async {
        let timeout = settings.settings.autoArchive
        guard !isArchiving, timeout != .never else { return }
        isArchiving = true
        defer { isArchiving = false }
        for model in windows() {
            var chosen: [UUID] = []
            for id in AutoArchivePolicy.tabsToArchive(model.archiveCandidates(), now: .now, timeout: timeout) {
                if await !model.isBusy(id) { chosen.append(id) }
            }
            guard !chosen.isEmpty else { continue }
            onArchive?(model.archive(chosen))
        }
    }

    /// Light sleep for every window: background tabs drop the pages WebKit keeps for Back/Forward (see
    /// `TabSleepPolicy.tabsToTrim`). Runs even with tab sleep set to Never, since the page itself keeps running.
    func trimPass() {
        let pressure = BatterySaverPolicy.trimPressure(monitor.conditions.memoryPressure, onBattery: savesBattery)
        for model in windows() {
            model.dropCachedPages(TabSleepPolicy.tabsToTrim(model.sleepCandidates(), now: .now, pressure: pressure))
        }
        if pressure == .critical { windows().forEach { $0.clearSpareProcesses() } }
        pruneSleepSnapshots()
    }

    /// Deletes the snapshots of tabs that were closed (or archived) while asleep.
    private func pruneSleepSnapshots() {
        let stored = Set(windows().flatMap(\.allTabs).filter(\.sleepSnapshotIsStored).map(\.id))
        if stored.count < storedSnapshots { SleepSnapshotStore.shared.prune(keeping: stored) }
        storedSnapshots = stored.count
    }

    /// One sweep over every window: light sleep, then sleep. Each window's selected tab is never put to sleep.
    func runPass() async {
        trimPass()
        guard !isRunningPass, settings.settings.tabSleep != .never else { return }
        isRunningPass = true
        defer { isRunningPass = false }
        let now = Date.now
        let models = windows()
        // The awake budget is app-wide, so judge all windows' background tabs together.
        var owner: [UUID: BrowserWindowModel] = [:]
        var candidates: [TabSleepCandidate] = []
        for model in models {
            for candidate in model.sleepCandidates() {
                owner[candidate.id] = model
                candidates.append(candidate)
            }
        }
        // A chosen tab may turn out to be busy. Mark it, and ask the policy again so the next-oldest tab
        // takes its place under the budget. Each round marks at least one tab, so this ends.
        var handled = Set<UUID>()
        let onBattery = savesBattery
        let timeout = settings.settings.tabSleep
        let pressure = monitor.conditions.memoryPressure
        // What would sleep without battery saver, so only the difference counts as battery saved.
        let normally = onBattery ? Set(TabSleepPolicy.tabsToSleep(candidates, now: now, timeout: timeout, pressure: pressure,
                                                                  maxAwakeBackgroundTabs: awakeBudget)) : []
        var avoided = 0.0
        while true {
            let chosen = TabSleepPolicy.tabsToSleep(candidates, now: now, timeout: timeout, pressure: pressure,
                                                    maxAwakeBackgroundTabs: awakeBudget, onBattery: onBattery)
                .filter { !handled.contains($0) }
            guard !chosen.isEmpty else { break }
            var foundBusy = false
            for id in chosen {
                handled.insert(id)
                let slept = await owner[id]?.sleepTab(id) ?? false
                if !slept, let index = candidates.firstIndex(where: { $0.id == id }) {
                    candidates[index].isBusy = true
                    foundBusy = true
                } else if slept, let index = candidates.firstIndex(where: { $0.id == id }) {
                    if onBattery, !normally.contains(id) {
                        avoided += BatterySaverPolicy.awakeMinutesAvoided(
                            idle: now.timeIntervalSince(candidates[index].lastActive),
                            normalTimeout: TabSleepPolicy.effectiveTimeout(timeout, pressure: pressure))
                    }
                    candidates.remove(at: index)
                }
            }
            if !foundBusy { break }
        }
        performance.creditBattery(tabMinutes: avoided)
    }

    // MARK: Memory budget

    /// One sample for all limits and the optional history. No polling cost when all three are off.
    func runBudgetPass() async {
        guard !isCheckingBudget else { return }
        isCheckingBudget = true
        defer { isCheckingBudget = false }
        repeat {
            let prefs = settings.settings
            let budget = prefs.memoryBudget.bytes
            let limits = Dictionary(prefs.spaces.compactMap { space in
                space.memoryBudget.bytes.map { (space.id, $0) }
            }, uniquingKeysWith: min)
            guard budget != nil || !limits.isEmpty || prefs.performanceHistory else {
                performance.updateMemory(used: 0, budget: nil)
                performance.spaceBytes = [:]
                return
            }
            var pids: [UUID: pid_t] = [:]
            for model in windows() {
                for tab in model.allTabs {
                    if let pid = model.liveWebView(for: tab.id)?.wispWebProcessID { pids[tab.id] = pid }
                }
            }
            let pagePIDs = Set(pids.values)
            let sampled = await Task.detached(priority: .utility) {
                (app: ProcessSampler.sample(getpid()), helpers: ProcessSampler.helpers(pagePIDs: pagePIDs).helpers)
            }.value
            guard let app = sampled.app else { return }
            guard prefs.memoryBudget == settings.settings.memoryBudget, prefs.spaces == settings.settings.spaces,
                  prefs.performanceHistory == settings.settings.performanceHistory else { continue }
            let byPID = Dictionary(sampled.helpers.map { ($0.sample.pid, $0.sample.footprint) }, uniquingKeysWith: max)
            let used = byPID.values.reduce(app.footprint, +)
            let shares = PerformancePolicy.shares(pids: pids, bytes: byPID)
            performance.updateMemory(used: used, budget: budget)
            let models = windows()
            let active = Set(models.map(\.spaceID))
            var owner: [UUID: BrowserWindowModel] = [:]
            var candidates: [TabSleepCandidate] = []
            var spaces: [UUID: UUID] = [:]
            var totals: [UUID: UInt64] = [:]
            for model in models {
                for candidate in model.sleepCandidates() {
                    owner[candidate.id] = model
                    candidates.append(candidate)
                    if !model.isPrivate, let space = model.spaceID(containing: candidate.id) {
                        spaces[candidate.id] = space
                        if let bytes = shares[candidate.id] { totals[space, default: 0] += bytes }
                    }
                }
            }
            performance.spaceBytes = totals
            if prefs.performanceHistory {
                let asleep = models.reduce(0) { $0 + $1.allTabs.filter(\.isSleeping).count }
                performance.history.record(.init(date: .now, bytes: used, sleeping: asleep,
                                                 background: candidates.filter { !$0.isSelected }.count))
            }
            let ids = PerformancePolicy.sleepers(candidates, spaces: spaces, active: active, footprints: shares,
                                                 limits: limits, total: used, global: budget, now: .now)
            for id in ids {
                guard prefs.memoryBudget == settings.settings.memoryBudget, prefs.spaces == settings.settings.spaces,
                      let model = owner[id], model.spaceID(containing: id) == spaces[id] || model.isPrivate else { continue }
                await model.sleepTab(id)
            }
            if let budget, used > budget {
                for model in models {
                    model.dropCachedPages(TabSleepPolicy.tabsToTrim(model.sleepCandidates(), now: .now, pressure: .warning))
                }
            }
            break
        } while !Task.isCancelled
    }
}
