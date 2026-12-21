import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// In the Shields panel: how strict WebKit is with this site (Standard, Hardened or Lockdown).
struct SiteHardeningRow: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        if let url = tab.url, ["http", "https"].contains(url.scheme?.lowercased()), ShieldsSite.key(for: url) != nil {
            let level = model.settings.settings.hardening.level(for: url)
            WispDivider()
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: level == .standard ? "lock.shield" : "lock.shield.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    Text("Security")
                    Spacer(minLength: 8)
                    WispMenuPicker("Security on this site", selection: Binding(
                        get: { level },
                        set: { model.setHardeningForSelectedSite($0) }),
                                   options: SiteHardeningWebKit.availableLevels, layout: .compact) { $0.displayName }
                }
                .font(.system(size: 12))
                if let note = SiteHardeningNote.text(for: level) {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Settings ▸ Privacy ▸ Security per site: the level for every site and the sites set otherwise.
struct SiteHardeningSection: View {
    let settings: SettingsStore

    var body: some View {
        let hardening = settings.settings.hardening
        let levels = SiteHardeningWebKit.availableLevels
        Section {
            WispMenuPicker("Every site", selection: Binding(
                get: { hardening.everySite },
                set: { new in settings.update { $0.hardening.setEverySite(new) } }),
                           options: levels, subtitle: SiteHardeningNote.text(for: hardening.everySite)) { $0.displayName }
            ForEach(hardening.sites.keys.sorted(), id: \.self) { site in
                HStack {
                    Text(site).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    WispMenuPicker("Security on \(site)", selection: Binding(
                        get: { settings.settings.hardening.sites[site] ?? hardening.everySite },
                        set: { new in settings.update { $0.hardening.sites[site] = new == $0.hardening.everySite ? nil : new } }),
                                   options: levels, layout: .compact) { $0.displayName }
                    Button {
                        settings.update { $0.hardening.sites[site] = nil }
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.wispText)
                    .wispHelp("Use the setting for every site on \(site)")
                    .accessibilityLabel("Remove \(site)")
                }
            }
        } header: {
            Text("Security per site")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        var text = "Hardened turns off the JavaScript JIT and adds memory protection, which blocks many attacks. Pages work as usual, a little slower. Lockdown also turns off web fonts, WebGL and other complex features, so some pages break. Set a site from the shield in the address bar."
        if !SiteHardeningWebKit.hasHardenedMode { text += " Hardened needs macOS 26.4 or later." }
        return text
    }
}

/// The line under a level: what it does, or that the Mac's own Lockdown Mode already covers everything.
@MainActor
enum SiteHardeningNote {
    static func text(for level: HardeningLevel) -> String? {
        if SiteHardeningWebKit.isSystemLockdownOn { return "This Mac is in Lockdown Mode, so every site already is." }
        return level == .standard ? nil : level.summary
    }
}
