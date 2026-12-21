import BrowserCore
import DesignSystem
import SwiftUI

/// In the Shields panel: "Forget this site when I close it". Not in private windows, which forget everything anyway.
struct ForgetSiteRow: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        if !model.isPrivate, let site = ForgetOnClose.site(for: tab.url) {
            let on = Binding(
                get: { model.settings.settings.forgetOnCloseSites.contains(site) },
                set: { new in
                    model.settings.update { if new { $0.forgetOnCloseSites.insert(site) } else { $0.forgetOnCloseSites.remove(site) } }
                    if new { SiteForgetter.shared.siteAdded(site) }
                })
            WispDivider()
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Forget this site when I close it", isOn: on)
                    .toggleStyle(WispSwitchToggleStyle())
                    .font(.system(size: 12))
                if on.wrappedValue {
                    Text("When no tab is on \(site), its cookies, data and history are removed. You'll be signed out.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Settings ▸ Privacy ▸ Forget when closed: the sites on the list.
struct ForgetOnCloseSection: View {
    let settings: SettingsStore

    var body: some View {
        let sites = settings.settings.forgetOnCloseSites.sorted()
        Section {
            if sites.isEmpty {
                Text("No sites yet").foregroundStyle(.secondary)
            }
            ForEach(sites, id: \.self) { site in
                HStack {
                    Text(site).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button {
                        settings.update { $0.forgetOnCloseSites.remove(site) }
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.wispText)
                    .wispHelp("Stop forgetting \(site)")
                    .accessibilityLabel("Stop forgetting \(site)")
                }
            }
        } header: {
            Text("Forget when closed")
        } footer: {
            Text("When the last tab on one of these sites closes, \(Brand.name) removes its cookies, site data, cache and its pages in History and Rewind, so you're signed out. Add a site from the shield in the address bar.")
        }
    }
}
