import Boosts
import BrowserCore
import DesignSystem
import SwiftUI

/// Daily site limits, under Focus mode: "youtube.com, 20 minutes a day", with today's use.
struct SiteLimitRows: View {
    let settings: SettingsStore
    /// Today's counts, while a limit is set.
    let tracker: SiteTimeTracker?
    @State private var newSite = ""
    @State private var newMinutes = 20

    var body: some View {
        ToolOptionHeading("Daily site limits", "Time counts while the site is in front. When it's up, the page blows away and the site rests until midnight. Five more minutes is always one click away.")
        ForEach(settings.settings.siteLimits) { limit in
            LabeledContent {
                HStack(spacing: 12) {
                    WispMenuPicker("Minutes", selection: minutes(for: limit), options: Array(SiteTimeLimit.choices), layout: .compact) { "\($0) min" }
                    .fixedSize()
                    Button("Remove") { settings.update { $0.siteLimits.removeAll { $0.site == limit.site } } }
                        .buttonStyle(.wispLink)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(limit.site)
                    Text(tracker?.ledger.usageText(limit, at: .now) ?? "0 of \(limit.minutes) minutes today")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        HStack {
            TextField("Add a site", text: $newSite, prompt: Text("youtube.com"))
                .wispField()
                .onSubmit(add)
            WispMenuPicker("Minutes", selection: $newMinutes, options: Array(SiteTimeLimit.choices), layout: .compact) { "\($0) min a day" }
            .fixedSize()
            Button("Add", action: add)
                .disabled(FocusBlocklist.normalizedSite(newSite) == nil)
        }
    }

    private func minutes(for limit: SiteTimeLimit) -> Binding<Int> {
        Binding(get: { limit.minutes }, set: { value in
            settings.update { settings in
                if let index = settings.siteLimits.firstIndex(where: { $0.site == limit.site }) {
                    settings.siteLimits[index].minutes = value
                }
            }
        })
    }

    private func add() {
        guard let site = FocusBlocklist.normalizedSite(newSite) else { return }
        settings.update { settings in
            settings.siteLimits.removeAll { $0.site == site }
            settings.siteLimits.append(SiteTimeLimit(site: site, minutes: newMinutes))
        }
        newSite = ""
    }
}

/// The watched parts of pages, with what they said last and when they were checked.
struct PageWatchList: View {
    let store: PageWatchStore

    var body: some View {
        if store.watches.isEmpty {
            Text("Nothing watched yet.").foregroundStyle(.secondary)
        }
        ForEach(store.watches) { watch in
            LabeledContent {
                HStack(spacing: 12) {
                    if store.checking == watch.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Check Now") { store.checkNow(watch.id) }.buttonStyle(.wispLink)
                    }
                    Button("Remove") { store.remove(watch.id) }.buttonStyle(.wispLink)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(watch.lastValue).lineLimit(1)
                    Text(detail(watch)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .wispHelp(watch.url.absoluteString)
        }
    }

    private func detail(_ watch: PageWatch) -> String {
        let site = PageWatchStore.site(watch.url) ?? watch.title
        if watch.isLost { return "\(site) · Can't find it on the page anymore" }
        let checked = watch.lastChecked.formatted(.relative(presentation: .named))
        if let changed = watch.lastChanged {
            return "\(site) · Changed \(changed.formatted(.relative(presentation: .named)))"
        }
        return "\(site) · Checked \(checked)"
    }
}

/// Calm presets, under Boosts: the boost gallery, every preset for every site in one place.
/// Turning one on saves it into that site's boost, as the boost panel does.
struct CalmPresetsGallery: View {
    let boosts: BoostStore
    @State private var expanded = false

    var body: some View {
        DisclosureGroup("Calm presets", isExpanded: $expanded) {
            ForEach(BoostPreset.all) { preset in
                let boost = current(for: preset)
                Toggle(isOn: Binding(get: { boost.map { $0.isEnabled && preset.isApplied(in: $0) } ?? false },
                                     set: { on in set(preset, on) })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(preset.site): \(preset.title)")
                        Text(preset.summary).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func siteURL(_ preset: BoostPreset) -> URL? { URL(string: "https://\(preset.site)/") }

    private func current(for preset: BoostPreset) -> Boost? { boosts.boost(for: siteURL(preset)) }

    private func set(_ preset: BoostPreset, _ on: Bool) {
        var boost = current(for: preset) ?? Boost(site: preset.site)
        let others = BoostPreset.presets(forSite: boost.site)
        if on { preset.apply(to: &boost) } else { preset.remove(from: &boost, keeping: others) }
        if boost.isEmpty { boosts.delete(boost.id) } else { boosts.save(boost) }
    }
}
