import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Speed & Memory: tab sleep (with what it costs), the memory budget, battery saver and prefetching.
struct PerformanceSettingsPane: View {
    let settings: SettingsStore
    let performance: PerformanceState

    var body: some View {
        Form {
            Section {
                WispMenuPicker("Put inactive tabs to sleep", selection: settings.binding(\.tabSleep), options: Array(TabSleepTimeout.allCases)) { $0.displayName }
                MemoryEstimateRow(sleep: settings.settings.tabSleep)
            } header: {
                Text("Memory")
            } footer: {
                Text("Sleeping tabs free their memory and reload when you come back. Tabs playing audio, using the camera or holding unsent text stay awake. When your Mac runs low on memory, tabs sleep sooner.")
            }
            Section {
                WispMenuPicker("Keep \(Brand.name) under", selection: settings.binding(\.memoryBudget),
                               options: Array(MemoryBudget.choices(physicalMemory: ProcessInfo.processInfo.physicalMemory))) {
                    $0.displayName
                }
                if settings.settings.memoryBudget != .off, performance.memoryBudget != nil {
                    LabeledContent("Using now") {
                        Text(performance.gaugeText).monospacedDigit()
                    }
                }
            } header: {
                Text("Memory budget")
            } footer: {
                Text("\(Brand.name) counts every page it has open. Over the budget, the tabs you used longest ago sleep first, and a small gauge in the sidebar shows how full it is.")
            }
            Section {
                ForEach(settings.settings.spaces) { space in
                    WispMenuPicker(space.name, selection: limit(for: space),
                                   options: MemoryBudget.choices(physicalMemory: ProcessInfo.processInfo.physicalMemory)) {
                        $0.displayName
                    }
                    if let cap = space.memoryBudget.bytes, let used = performance.spaceBytes[space.id] {
                        LabeledContent("Page memory") { Text(MemoryBudgetPolicy.usageText(used: used, budget: cap)) }
                    }
                }
            } header: {
                Text("Memory by Space")
            } footer: {
                Text("Each limit covers measurable page memory across windows. Shared processes are divided among tabs. The overall budget favors active Spaces. Busy and visible tabs stay awake.")
            }
            Section {
                Toggle("Automatic Lightweight Mode", isOn: settings.binding(\.automaticLightweight))
                if performance.lightweight {
                    Label("Reducing effects and background activity", systemImage: "leaf.fill").foregroundStyle(.secondary)
                }
                Toggle("Save battery when unplugged", isOn: settings.binding(\.batterySaver))
                if settings.settings.batterySaver, let saved = performance.batterySavings.summary(on: .now) {
                    LabeledContent("Today") { Text(saved) }
                }
            } header: {
                Text("Battery")
            } footer: {
                Text("Automatic mode uses solid surfaces, reduces motion and pauses prefetching at 20% battery or below, or in Low Power Mode. It also activates battery saver, which shortens tab sleep to 5 minutes and limits autoplay. Battery savings are estimates.")
            }
            Section {
                WispMenuPicker("Open pages faster", selection: settings.binding(\.prefetch), options: Array(PrefetchLevel.allCases)) { $0.displayName }
                Toggle("Wake a sleeping tab when I linger over it", isOn: settings.binding(\.predictiveWake))
                    .disabled(settings.settings.prefetch == .off)
            } header: {
                Text("Speed")
            } footer: {
                Text("Connect early starts connecting to a site when you point at a link or a sleeping tab, and to the command bar's top result while you type (only the site, never what you typed). Preload pages also loads the command bar's top result while you type, which uses more memory. Both pause in Low Power Mode, and preloading pauses on cellular or Low Data networks. Predictive wake can reload one HTTPS page per window before you click. It waits 0.65 seconds and stays off in private windows, on battery, on metered networks and under memory pressure.")
            }
            Section {
                Toggle("Keep performance history this session", isOn: settings.binding(\.performanceHistory))
            } header: {
                Text("Activity Monitor")
            } footer: {
                Text("Sample memory and tab counts once a minute, even when Window › Activity Monitor is closed. The latest 120 samples stay in memory. Turn this off to clear them.")
            }
        }
        .formStyle(.wisp)
    }

    private func limit(for space: Space) -> Binding<MemoryBudget> {
        Binding(get: { settings.settings.spaces.first { $0.id == space.id }?.memoryBudget ?? .off },
                set: { value in
                    settings.update { prefs in
                        if let i = prefs.spaces.firstIndex(where: { $0.id == space.id }) {
                            prefs.spaces[i].memoryBudget = value
                        }
                    }
                })
    }
}

/// "With 20 tabs open, Wisp uses about 150 MB" for the chosen sleep setting.
struct MemoryEstimateRow: View {
    let sleep: TabSleepTimeout
    var openTabs = 20

    var body: some View {
        let megabytes = MemoryEstimate.megabytes(openTabs: openTabs, sleep: sleep)
        let awake = MemoryEstimate.awakeTabs(openTabs: openTabs, sleep: sleep)
        LabeledContent("With \(openTabs) tabs open") {
            Text("about \(megabytes) MB")
                .monospacedDigit()
        }
        .wispHelp("A rough estimate: about \(awake) tabs stay awake at ~20 MB each; sleeping tabs use almost nothing.")
    }
}
