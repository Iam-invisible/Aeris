import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Tools ▸ Mods: the way into the store, your installed mods with their switches, and the volumes.
///
/// Why only installed mods: the store is where you look around; Settings is where you manage what you've got.
struct ModsSettingsSection: View {
    let settings: SettingsStore

    var body: some View {
        let mods = settings.settings.mods
        let installed = mods.installedMods
        LabeledContent {
            Button("Browse Mods") {
                NSApp.sendAction(#selector(AppController.showModsStore(_:)), to: nil, from: nil)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Mods store")
                Text(installed.isEmpty ? "No mods installed yet." : "\(installed.count) installed")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        ForEach(installed) { mod in
            Toggle(isOn: Binding(get: { settings.settings.mods.isOn(mod.id) },
                                 set: { on in settings.update { $0.mods.set(mod.id, on: on) } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mod.title)
                    Text(mod.kind.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        if mods.active(.browserSounds) != nil || mods.active(.keyboardSounds) != nil {
            volumeRow("Sound volume", \.mods.soundVolume)
        }
        if mods.active(.ambience) != nil {
            volumeRow("Ambience volume", \.mods.ambienceVolume)
        }
        if mods.hasAnyOn {
            Button("Turn off all mods") { settings.update { $0.mods.turnAllOff() } }
                .buttonStyle(.wispLink)
        }
    }

    private func volumeRow(_ title: String, _ keyPath: WritableKeyPath<BrowserSettings, Double>) -> some View {
        LabeledContent(title) {
            WispSlider(title, value: settings.binding(keyPath))
                .frame(maxWidth: 220)
        }
    }
}
