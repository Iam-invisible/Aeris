import AppKit
import BrowserCore
import Foundation

/// Benchmark mode, used by `Tools/bench/run.sh`. It only exists when the app is launched with
/// `WISP_BENCH_OUTPUT` set, so normal launches never create it.
///
/// It runs in a private window (nothing is written to history or the saved session), opens the test
/// pages one by one, and writes a JSON report:
/// - launch time (process start → first window drawn),
/// - UI-process memory when idle,
/// - for each tab count: page-load times, UI memory, WebKit helper memory (WebContent/Networking/GPU
///   processes started by this run), and tab-switch time,
/// - at the largest count, the same memory after putting every background tab to sleep.
@MainActor
final class BenchmarkRunner {
    struct Config {
        var output: URL
        var urlTemplate: String
        var tabCounts: [Int]

        static func fromEnvironment() -> Config? {
            let env = ProcessInfo.processInfo.environment
            guard let output = env["WISP_BENCH_OUTPUT"], !output.isEmpty else { return nil }
            let counts = (env["WISP_BENCH_TABS"] ?? "").split(separator: ",").compactMap { Int($0) }.sorted()
            return Config(output: URL(fileURLWithPath: output),
                          urlTemplate: env["WISP_BENCH_URL_TEMPLATE"] ?? "http://127.0.0.1:8770/page-%d.html",
                          tabCounts: counts)
        }
    }

    struct Stage: Codable {
        var tabs: Int
        var pageLoadMedianMs: Double
        var pageLoadP95Ms: Double
        var uiFootprintMB: Double
        var webKitFootprintMB: Double
        var webContentProcesses: Int
        var tabSwitchMedianMs: Double?
        var tabSwitchP95Ms: Double?
    }

    struct Report: Codable {
        var date: Date
        var launchMs: Double
        var idleUIFootprintMB: Double
        var stages: [Stage] = []
        var afterSleep: Stage?
    }

    private let config: Config
    private let model: BrowserWindowModel
    private let window: NSWindow
    private var baselineWebKitPIDs: Set<pid_t> = []
    private var loadTimes: [Double] = []

    init(config: Config, model: BrowserWindowModel, window: NSWindow) {
        self.config = config
        self.model = model
        self.window = window
    }

    func run() async {
        window.displayIfNeeded()
        let launchMs = ProcessMetrics.processStartDate().map { Date.now.timeIntervalSince($0) * 1000 } ?? -1
        baselineWebKitPIDs = Set(ProcessMetrics.webKitProcesses().keys)
        try? await Task.sleep(for: .seconds(2))
        var report = Report(date: .now, launchMs: launchMs, idleUIFootprintMB: Self.mb(ProcessMetrics.ownFootprint()))

        var opened = 0
        for count in config.tabCounts {
            loadTimes = []
            while opened < count {
                opened += 1
                await openAndLoad(index: opened)
            }
            try? await Task.sleep(for: .seconds(3))
            var stage = measure(tabs: count)
            if count >= 2 {
                let switches = measureTabSwitches(rounds: 30)
                stage.tabSwitchMedianMs = Self.percentile(switches, 0.5)
                stage.tabSwitchP95Ms = Self.percentile(switches, 0.95)
            }
            report.stages.append(stage)
        }

        if opened > 1 {
            for tab in model.store.tabs where tab.id != model.store.selectedID {
                await model.sleepTab(tab.id, force: true)
            }
            try? await Task.sleep(for: .seconds(3))
            report.afterSleep = measure(tabs: opened)
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(report).write(to: config.output)
        NSApp.terminate(nil)
    }

    private func openAndLoad(index: Int) async {
        guard let url = URL(string: String(format: config.urlTemplate, index)) else { return }
        let start = Date.now
        let tab = model.openNewTab(url: url)
        let deadline = Date.now.addingTimeInterval(15)
        // openNewTab starts the load; wait for it to begin, then to finish.
        while Date.now < deadline, !tab.isLoading, tab.title.isEmpty {
            try? await Task.sleep(for: .milliseconds(5))
        }
        while Date.now < deadline, tab.isLoading {
            try? await Task.sleep(for: .milliseconds(5))
        }
        loadTimes.append(Date.now.timeIntervalSince(start) * 1000)
    }

    private func measure(tabs: Int) -> Stage {
        let helpers = ProcessMetrics.webKitProcesses().filter { !baselineWebKitPIDs.contains($0.key) }
        let helperBytes = helpers.keys.compactMap(ProcessMetrics.footprint(of:)).reduce(0, +)
        return Stage(tabs: tabs,
                     pageLoadMedianMs: Self.percentile(loadTimes, 0.5),
                     pageLoadP95Ms: Self.percentile(loadTimes, 0.95),
                     uiFootprintMB: Self.mb(ProcessMetrics.ownFootprint()),
                     webKitFootprintMB: Self.mb(helperBytes),
                     webContentProcesses: helpers.values.filter { $0.contains("WebContent") }.count)
    }

    /// Time from "select this tab" until the window has laid out and drawn it, for already-loaded tabs.
    private func measureTabSwitches(rounds: Int) -> [Double] {
        let ids = model.store.tabs.filter { model.hasLiveWebView($0) }.map(\.id)
        guard ids.count >= 2 else { return [] }
        var samples: [Double] = []
        for round in 0..<rounds {
            let id = ids[round % ids.count]
            guard id != model.store.selectedID else { continue }
            let start = CACurrentMediaTime()
            model.select(id)
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            samples.append((CACurrentMediaTime() - start) * 1000)
        }
        return samples
    }

    private static func mb(_ bytes: UInt64) -> Double { (Double(bytes) / 1_048_576 * 10).rounded() / 10 }

    private static func percentile(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let index = min(Int((Double(sorted.count - 1) * p).rounded()), sorted.count - 1)
        return (sorted[index] * 10).rounded() / 10
    }
}
