import BrowserCore
import DesignSystem
import Shields
import SwiftUI

/// The shield in the address pill (sidebar) or tab bar (compact): shows how much the page had blocked, and
/// opens a small panel to turn Shields off for the site.
struct ShieldsButton: View {
    let model: BrowserWindowModel
    /// In the sidebar's address pill: hidden until the pointer is over the pill (`isRevealed`), unless Shields
    /// are off for this site or the panel is open, so at rest the pill shows just the address.
    var isQuiet = false
    var isRevealed = true
    @State private var showsPanel = false
    @State private var hovering = false

    var body: some View {
        if let tab = model.selectedTab, tab.url != nil {
            let on = model.shieldsOnForSelectedSite
            Button { showsPanel.toggle() } label: {
                HStack(spacing: 3) {
                    WispIconView(on ? .shields : .shieldsOff, size: 14)
                    if on, tab.blockedCount > 0 {
                        Text(tab.blockedCount, format: .number.notation(.compactName))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    }
                }
                .foregroundStyle(on ? Color.primary.opacity(0.7) : Color.secondary)
                .padding(.horizontal, 6)
                .frame(minWidth: 24, minHeight: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering || showsPanel ? 0.09 : 0)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .wispHelp(on ? "Shields are on (\(tab.blockedCount) blocked)" : "Shields are off for this site")
            .accessibilityLabel("Shields")
            .accessibilityValue(on ? "\(tab.blockedCount) blocked" : "Off for this site")
            .opacity(isQuiet && on && !isRevealed && !showsPanel ? 0 : 1)
            .allowsHitTesting(!isQuiet || !on || isRevealed || showsPanel)
            .wispPopover(isPresented: $showsPanel) {
                ShieldsPanel(model: model, tab: tab) { showsPanel = false }
            }
        }
    }
}

struct ShieldsPanel: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    let close: () -> Void

    var body: some View {
        let level = model.settings.settings.shieldsLevel
        let on = model.shieldsOnForSelectedSite
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: on ? "shield.lefthalf.filled" : "shield.slash")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(on ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary))
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Shields").font(.system(size: 13, weight: .semibold))
                    Text(tab.displayHost ?? "").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if level != .off {
                    WispSwitch("Shields on this site", isOn: Binding(
                        get: { model.shieldsOnForSelectedSite },
                        set: { model.setShieldsForSelectedSite($0) }))
                }
            }

            Text(statusLine(level: level, on: on))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if on, level != .off { TrackersList(tab: tab) }
            SitePermissionRows(model: model, tab: tab)
            SiteHardeningRow(model: model, tab: tab)
            ForgetSiteRow(model: model, tab: tab)

            WispDivider()
            HStack {
                if level == .off {
                    Button("Turn On Shields") { model.settings.update { $0.shieldsLevel = .standard } }
                        .buttonStyle(.wispPill)
                }
                Spacer()
                Button("Shields settings…") {
                    close()
                    model.showAppPage(.settings, pane: .privacy)
                }
                .buttonStyle(.wispText)
            }
            .font(.system(size: 12))
        }
        .padding(14)
        .frame(width: 270)
    }

    private func statusLine(level: ShieldsLevel, on: Bool) -> String {
        if level == .off { return "Shields are off for all sites." }
        if !on { return "Shields are off on this site, so its ads and trackers can load." }
        if let shields = model.shields, !shields.isReady {
            if case .failed = shields.status { return "Couldn't download the filter lists. \(Brand.name) will try again soon." }
            return "Getting the filter lists ready…"
        }
        switch tab.blockedCount {
        case 0: return "Nothing blocked on this page yet."
        case 1: return "1 ad or tracker blocked on this page."
        default: return "\(tab.blockedCount.formatted()) ads and trackers blocked on this page."
        }
    }
}

/// Privacy and security settings: blocking level, cookie banners, link cleaning, the sites where Shields
/// are off, lifetime stats, the filter lists' status, HTTPS-only and fraud warnings.
struct ShieldsSettingsSection: View {
    let settings: SettingsStore
    let shields: ShieldsService
    let stats: ShieldsStatsStore

    var body: some View {
        let current = settings.settings
        Section {
            WispMenuPicker("Block ads and trackers", selection: settings.binding(\.shieldsLevel), options: Array(ShieldsLevel.allCases)) { $0.displayName }
            Toggle("Hide and decline cookie banners", isOn: settings.binding(\.hideCookieBanners))
                .disabled(current.shieldsLevel == .off)
            Toggle("Remove tracking from links", isOn: settings.binding(\.cleanLinks))
            Toggle("Ask sites not to sell or share my data", isOn: settings.binding(\.globalPrivacyControl))
            if !current.shieldsOffSites.isEmpty {
                DisclosureGroup(current.shieldsOffSites.count == 1
                                ? "Turned off on 1 site" : "Turned off on \(current.shieldsOffSites.count) sites") {
                    ForEach(current.shieldsOffSites.sorted(), id: \.self) { site in
                        HStack {
                            Text(site)
                            Spacer()
                            Button {
                                settings.update { $0.shieldsOffSites.remove(site) }
                            } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.wispText)
                            .wispHelp("Turn Shields back on for \(site)")
                            .accessibilityLabel("Turn Shields back on for \(site)")
                        }
                    }
                }
            }
            if current.shieldsLevel != .off {
                HStack {
                    Text(statusText).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Update Now") { shields.updateNow() }
                        .disabled(shields.status == .updating)
                }
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Standard uses EasyList, EasyPrivacy and Peter Lowe's list. Strict adds uBlock Origin's lists, which block more but can break a few sites. Lists come straight from their maintainers and are checked every few days. Removing tracking from links strips tags like utm_source and fbclid. Asking sites not to sell or share your data uses Global Privacy Control, which some places, like California, require many sites to honor. It applies from the next page you load.")
        }
        ShieldsStatsSection(stats: stats)
        Section {
            Toggle("Always use secure connections", isOn: settings.binding(\.httpsOnly))
            Toggle("Warn about fraudulent websites", isOn: settings.binding(\.fraudWarnings))
        } header: {
            Text("Security")
        } footer: {
            Text("\(Brand.name) opens every site over HTTPS, and asks first if a site can't do it. Fraud warnings check sites against Safe Browsing's list of known phishing and malware sites, like Safari does.")
        }
    }

    private var statusText: String {
        switch shields.status {
        case .updating: return "Updating filter lists…"
        case .failed(let message) where !shields.isReady: return "Couldn't download filter lists: \(message)"
        default:
            guard shields.isReady else { return "Filter lists not downloaded yet" }
            var text = "\(shields.activeRuleCount.formatted()) rules"
            if let checked = shields.lastChecked {
                text += " · checked \(checked.formatted(.relative(presentation: .named)))"
            }
            return text
        }
    }
}

/// Lifetime blocking totals, kept on this Mac only.
struct ShieldsStatsSection: View {
    let stats: ShieldsStatsStore
    @State private var showsCard = false

    var body: some View {
        let current = stats.stats
        Section {
            LabeledContent("Ads and trackers blocked") {
                Text(current.blocked.formatted()).monospacedDigit()
            }
            let top = current.topSites(5)
            if !top.isEmpty {
                DisclosureGroup("Most blocked") {
                    ForEach(top, id: \.site) { entry in
                        LabeledContent {
                            Text(entry.count.formatted()).monospacedDigit()
                        } label: {
                            if let owner = TrackerCompanies.owner(ofSite: entry.site) {
                                Text("\(entry.site) \(Text("· \(owner.company)").foregroundStyle(.secondary))")
                            } else {
                                Text(entry.site)
                            }
                        }
                    }
                }
            }
        } header: {
            Text("Shields stats")
        } footer: {
            HStack {
                Text("Since \(current.since.formatted(date: .abbreviated, time: .omitted)). Private windows aren't counted.")
                Spacer()
                if current.blocked > 0 {
                    Button("Weekly Card…") { showsCard = true }.controlSize(.small)
                    Button("Reset Stats") { stats.reset() }.controlSize(.small)
                }
            }
            .buttonStyle(.wispSecondary)
            .wispSheet(isPresented: $showsCard) { PrivacyCardSheet(stats: stats) }
        }
    }
}
