import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ Privacy: how much to block, cookie pop-ups, tracking in links, HTTPS and fraud warnings.
struct PrivacyStep: View {
    let settings: SettingsStore

    var body: some View {
        let level = settings.settings.shieldsLevel
        VStack(alignment: .leading, spacing: 20) {
            SetupGroup(title: "Block ads and trackers", footnote: footnote(level)) {
                WispSegmentedPicker(selection: settings.binding(\.shieldsLevel), options: Array(ShieldsLevel.allCases)) { $0.displayName }
                    .frame(width: 280)
                    .accessibilityLabel("Block ads and trackers")
            }
            SetupGroup(title: "Also") {
                Toggle("Hide and decline cookie pop-ups", isOn: settings.binding(\.hideCookieBanners))
                    .disabled(level == .off)
                Toggle("Remove tracking from links", isOn: settings.binding(\.cleanLinks))
                Toggle("Ask sites not to sell or share my data", isOn: settings.binding(\.globalPrivacyControl))
                Toggle("Always use secure connections", isOn: settings.binding(\.httpsOnly))
                Toggle("Warn about fraudulent websites", isOn: settings.binding(\.fraudWarnings))
            }
            .toggleStyle(.wispCheckbox)
        }
    }

    private func footnote(_ level: ShieldsLevel) -> String {
        switch level {
        case .off: "Nothing is blocked. You can still turn Shields on for a single site."
        case .standard: "Blocks most ads and trackers without breaking sites. A good place to start."
        case .strict: "Adds uBlock Origin's lists, which block more. A few sites may need Shields turned off."
        }
    }
}

/// Setup ▸ Speed and memory: tab sleep with what it costs, preloading and auto-archive.
struct PerformanceStep: View {
    let settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SetupGroup(title: "Put inactive tabs to sleep",
                       footnote: "A rough estimate. Tabs playing audio, using the camera or holding unsent text stay awake.") {
                WispMenuPicker("Put inactive tabs to sleep", selection: settings.binding(\.tabSleep), options: Array(TabSleepTimeout.allCases), layout: .compact) { $0.displayName }
                .fixedSize()
                let sleep = settings.settings.tabSleep
                Text("With 20 tabs open, \(Brand.name) uses about \(MemoryEstimate.megabytes(openTabs: 20, sleep: sleep)) MB.")
                    .font(.callout)
                    .monospacedDigit()
            }
            SetupGroup(title: "Open pages faster",
                       footnote: "Preloading pauses in Low Power Mode and on cellular networks.") {
                WispMenuPicker("Open pages faster", selection: settings.binding(\.prefetch), options: Array(PrefetchLevel.allCases), layout: .compact) { $0.displayName }
                .fixedSize()
            }
            SetupGroup(title: "Archive tabs you haven't used",
                       footnote: "Archived tabs close by themselves and stay in History for 30 days. Pinned tabs are never archived.") {
                WispMenuPicker("Archive tabs you haven't used", selection: settings.binding(\.autoArchive), options: Array(AutoArchiveTimeout.allCases), layout: .compact) { $0.displayName }
                .fixedSize()
            }
        }
    }
}

/// Setup ▸ Search: the search engine and its suggestions.
struct SearchStep: View {
    let settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SetupGroup(title: "Search engine") {
                WispRadioGroup("Search engine", selection: settings.binding(\.searchEngine), options: Array(SearchEngine.allCases)) { $0.displayName }
            }
            SetupGroup(title: "Suggestions",
                       footnote: "Suggestions send what you type to your search engine. History and bookmark matches never leave your Mac.") {
                Toggle("Show search engine suggestions", isOn: settings.binding(\.searchSuggestionsEnabled))
                    .toggleStyle(.wispCheckbox)
            }
        }
    }
}

/// Setup ▸ Default browser: the button, and where links from other apps open.
struct DefaultBrowserStep: View {
    let settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            DefaultBrowserButton(prominent: true)
            SetupGroup(title: "Open links from other apps",
                       footnote: "A mini window is a small window you can glance at and close, or turn into a tab.") {
                WispRadioGroup("Open links from other apps", selection: settings.binding(\.externalLinks), options: Array(ExternalLinkTarget.allCases)) { $0.displayName }
            }
        }
    }
}
