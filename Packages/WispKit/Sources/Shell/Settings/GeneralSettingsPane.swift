import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ General: default browser, what opens at launch, links from other apps, the downloads list,
/// and setup.
struct GeneralSettingsPane: View {
    let context: SettingsContext

    var body: some View {
        let settings = context.settings
        Form {
            Section {
                LabeledContent("Default browser") { DefaultBrowserButton() }
                Toggle("Reopen tabs from last time", isOn: settings.binding(\.restoreSessionOnLaunch))
                Toggle(isOn: settings.binding(\.handoff)) {
                    WispInfoLabel("Handoff to iPhone", info: "The page you're on shows up on your iPhone or iPad, signed in to the same Apple Account, so you can keep reading there. Private windows never hand off.")
                }
            }
            LinkRoutingSettingsSection(settings: settings)
            Section {
                WispMenuPicker("Remove downloads from the list", selection: settings.binding(\.downloadsRetention), options: Array(DownloadsRetention.allCases)) { $0.displayName }
            } header: {
                Text("Downloads")
            } footer: {
                Text("Files stay in your Downloads folder. Downloads from private windows leave the list when you close them.")
            }
            Section {
                LabeledContent {
                    Button("Open setup…", action: context.runSetup)
                } label: {
                    WispInfoLabel("Set up \(Brand.name) again", info: "Walks through layout, look, Spaces, privacy and import again. Nothing you have is removed.")
                }
            }
        }
        .formStyle(.wisp)
    }
}
