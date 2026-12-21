import BrowserCore
import DesignSystem
import SwiftUI

/// The panic button's key: a recorder, plus Opera GX's F12 one click away. Shared by setup and Settings ▸ Privacy.
struct PanicShortcutPicker: View {
    let settings: SettingsStore
    @State private var notice: String?

    private static let gxKey = KeyShortcut(.f12, [])

    var body: some View {
        let map = settings.shortcuts
        let current = map.shortcut(for: .panic)
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 8) {
                if current != Self.gxKey {
                    Button("Use F12") { record(Self.gxKey) }
                        .buttonStyle(.wispText)
                        .font(.system(size: 12))
                        .wispHelp("Opera GX's key. On most Macs, hold fn and press F12")
                }
                ShortcutRecorder(shortcut: current) { record($0) }
                    .fixedSize()
            }
            if let notice {
                Text(notice).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func record(_ shortcut: KeyShortcut?) {
        if let shortcut, let problem = ShortcutMap.problem(with: shortcut) {
            notice = "\(shortcut.displayString) can't be used. \(problem.message)"
            return
        }
        let result = settings.shortcuts.assigning(shortcut, to: .panic)
        settings.update { $0.customShortcuts = result.overrides }
        if let other = result.removedFrom, let shortcut {
            notice = "\(shortcut.displayString) was taken from \(other.title.lowercased())."
        } else {
            notice = shortcut == Self.gxKey ? "On most Macs, hold fn and press F12." : nil
        }
    }
}

/// Settings ▸ Privacy ▸ Panic button: its key and the page it shows.
struct PanicSettingsSection: View {
    let settings: SettingsStore

    var body: some View {
        Section {
            LabeledContent {
                PanicShortcutPicker(settings: settings)
            } label: {
                HStack(spacing: 4) {
                    Text("Key")
                    WispInfoButton("Press it again to bring your tabs back.")
                }
            }
            WispMenuPicker("Shows", selection: settings.binding(\.panic.page), options: PanicPage.allCases) { $0.title }
        } header: {
            Text("Panic button")
        } footer: {
            Text("Hides every tab and mutes every page behind a calm page, in every window. Nothing is closed or reloaded. Also in Window ▸ Panic Button and the ⚡ Tools menu.")
        }
    }
}
