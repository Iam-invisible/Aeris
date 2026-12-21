import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowController {
    @objc func openPrivacyCenter(_ sender: Any?) { model.showAppPage(.privacyCenter) }
}

/// A live, per-window view of permission decisions and WebKit extension requests.
struct PrivacyCenter: View {
    let model: BrowserWindowModel
    let state: WindowPrivacy
    @State private var extensions = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Label(model.isDisposable ? "Temporary identity" : model.isPrivate ? "Private window" : "This window",
                          systemImage: "lock.shield")
                    Spacer()
                    Button("New temporary identity") {
                        NSApp.sendAction(#selector(AppController.newTemporaryIdentity(_:)), to: nil, from: nil)
                    }
                }
                Text("Each temporary window starts signed out with its own cookies and no browser extensions. Closing it discards site data. Files you download stay on your Mac.")
                    .foregroundStyle(.secondary)
            }
            if !state.session.grants.isEmpty {
                Section("Timed access in this window") {
                    ForEach(state.session.grants) { grant in
                        HStack {
                            Text(grant.site).lineLimit(1).truncationMode(.middle)
                            Text(grant.permission.displayName).foregroundStyle(.secondary)
                            Spacer()
                            Text(grant.expires, style: .timer).monospacedDigit()
                            Button(grant.permission == .location ? "End and reload" : "End access") {
                                state.revoke(grant)
                            }
                        }
                    }
                }
            }
            Section {
                HStack {
                    Picker("Activity", selection: $extensions) {
                        Text("Privacy receipts").tag(false)
                        Text("Extension activity").tag(true)
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 330)
                    Spacer()
                    Button("Clear") { state.clear(extensions: extensions) }.disabled(entries.isEmpty)
                }
                Text(extensions ? "Only requests WebKit reports to \(Brand.name) appear here. Extension scripts can run without a report."
                     : "Camera, microphone, location and clipboard requests in this window. A request doesn’t confirm access.")
                    .foregroundStyle(.secondary)
                if entries.isEmpty {
                    Text(enabled ? "No activity yet" : "Recording is off").foregroundStyle(.secondary)
                }
                ForEach(entries) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.host).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Text(entry.activity).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(entry.result)
                        Text(entry.date, style: .time).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Up to 200 recent events across both lists. Closing this window clears them.")
            }
            PrivacySettingsSection(settings: model.settings)
        }
        .formStyle(.grouped)
        .frame(maxWidth: 820)
    }

    private var entries: [PrivacyReceipt] { state.session.receipts.reversed().filter { $0.isExtension == extensions } }
    private var enabled: Bool {
        let prefs = model.settings.settings.privacy
        return extensions ? prefs.logsExtensions : prefs.receipts
    }
}

/// Shared controls for Settings and Privacy Center.
struct PrivacySettingsSection: View {
    let settings: SettingsStore
    @State private var site = ""

    private func toggle(_ key: WritableKeyPath<PrivacyPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { settings.settings.privacy[keyPath: key] },
                set: { value in settings.update { $0.privacy[keyPath: key] = value } })
    }

    var body: some View {
        Section("Privacy across windows") {
            Picker("Profile", selection: Binding(get: { settings.settings.privacy.strict },
                                                  set: { value in settings.update { $0.setStrictPrivacy(value) } })) {
                Text("Everyday").tag(false)
                Text("Strict").tag(true)
            }.pickerStyle(.segmented).frame(maxWidth: 340)
            Text("Strict strengthens Shields, enables HTTPS-only and tracking protections, and turns off prefetch and search suggestions. Site exceptions still apply. Everyday restores your previous choices.")
                .foregroundStyle(.secondary)
            Toggle("Keep privacy receipts until each window closes", isOn: toggle(\.receipts))
            Toggle("Notify me about clipboard requests", isOn: toggle(\.clipboardAlerts))
            Text("Detects standard clipboard API calls on newly loaded pages. Some sites can bypass detection. \(Brand.name) never reads clipboard contents for these alerts.")
                .foregroundStyle(.secondary)
            Toggle("Log extension activity until window close", isOn: toggle(\.logsExtensions))
        }
        Section("Protected sites") {
            HStack {
                TextField("Site", text: $site, prompt: Text("example.com")).textFieldStyle(.roundedBorder).onSubmit(add)
                Button("Protect", action: add).disabled(PrivacyPreferences.site(site) == nil)
            }
            ForEach(settings.settings.privacy.protectedSites.sorted(), id: \.self) { host in
                HStack {
                    Text(host)
                    Spacer()
                    Button("Remove") { settings.update { $0.privacy.protectedSites.remove(host) } }
                }
            }
            Text("Includes subdomains. \(Brand.name) skips screenshots, previews, new Rewind entries and assistant page context. Rewind omits back and forward lists for all tabs while any site is protected. Existing saves, history and macOS screenshots are unaffected.")
                .foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard let host = PrivacyPreferences.site(site) else { return }
        settings.update { $0.privacy.protectedSites.insert(host) }
        site = ""
    }
}
