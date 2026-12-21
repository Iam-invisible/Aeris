import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Privacy ▸ Touch ID lock: private windows' lock, which Spaces are locked, and when they lock again.
struct LockSettingsSection: View {
    let settings: SettingsStore

    var body: some View {
        let lockPrivate = Binding(
            get: { settings.settings.lock.lockPrivateWindows },
            set: { on in
                // You're turning it on, so the private windows open now stay open; turning it off asks first.
                if on {
                    AppLock.shared.open(.privateWindows)
                    settings.update { $0.lock.lockPrivateWindows = true }
                } else {
                    Task { @MainActor in
                        if await AppLock.shared.confirmRemoving("private windows") {
                            settings.update { $0.lock.lockPrivateWindows = false }
                        }
                    }
                }
            })
        let relock = Binding(get: { settings.settings.lock.relock }, set: { new in settings.update { $0.lock.relock = new } })
        let locked = settings.settings.spaces.filter(\.isLocked)
        Section {
            Toggle("Lock private windows", isOn: lockPrivate)
                .toggleStyle(.wisp)
            WispMenuPicker("Lock again", selection: relock, options: RelockDelay.allCases) { $0.displayName }
            HStack {
                Text(locked.isEmpty ? "No Spaces locked" : "Locked Spaces: " + locked.map(\.name).joined(separator: ", "))
                    .foregroundStyle(locked.isEmpty ? .secondary : .primary)
                Spacer()
                Button("Lock Now") { AppLock.shared.lockAll() }
                    .fixedSize()
                    .disabled(locked.isEmpty && !settings.settings.lock.lockPrivateWindows)
            }
        } header: {
            Text("Touch ID lock")
        } footer: {
            Text("A locked Space or private window hides its tabs until you unlock it with Touch ID or your Mac's password. Lock a Space in its editor (right-click it). Everything locks again when your Mac locks or sleeps, and when you quit. Also in Window ▸ Lock Now.")
        }
    }
}
