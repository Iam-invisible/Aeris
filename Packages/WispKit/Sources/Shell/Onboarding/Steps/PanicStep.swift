import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ A panic button: pick the key now, so it's there the moment you need it.
struct PanicStep: View {
    let settings: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SetupGroup(title: "Your panic key", footnote: "Click the key box, then press the keys you want. Every window hides its tabs and mutes; nothing is closed.") {
                HStack {
                    Text("Panic button").font(.system(size: 13))
                    Spacer()
                    PanicShortcutPicker(settings: settings)
                }
            }
            SetupGroup(title: "What it shows") {
                WispSegmentedPicker(selection: settings.binding(\.panic.page), options: PanicPage.allCases) { $0.title }
            }
            Text("Also in Window ▸ Panic Button and the ⚡ Tools menu. Change it any time in Settings ▸ Privacy.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
