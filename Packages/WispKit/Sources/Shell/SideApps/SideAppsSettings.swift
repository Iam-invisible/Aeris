import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Tools ▸ Side apps: the bar, how many apps stay loaded, and each docked app.
struct SideAppsSettings: View {
    let settings: SettingsStore

    var body: some View {
        let current = settings.settings.sideApps
        Toggle("Show the side apps bar", isOn: settings.binding(\.sideApps.showsBar))
        WispMenuPicker("Keep loaded after closing", selection: settings.binding(\.sideApps.keepLoaded),
                       options: [0, 1, 3, 5]) { count in
            switch count {
            case 0: "None"
            case 1: "The last app"
            default: "The last \(count) apps"
            }
        }
        if current.apps.isEmpty {
            Text("No side apps yet.").foregroundStyle(.secondary)
        }
        ForEach(current.apps) { app in
            LabeledContent {
                HStack(spacing: 12) {
                    Toggle("Phone layout", isOn: phoneLayout(app.id))
                        .toggleStyle(.checkbox)
                    Button("Remove") { remove(app.id) }.buttonStyle(.wispLink)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                    Text(app.url.host() ?? "").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func phoneLayout(_ id: UUID) -> Binding<Bool> {
        Binding(get: { settings.settings.sideApps.apps.first { $0.id == id }?.usesPhoneLayout ?? false },
                set: { on in
                    settings.update { s in
                        guard let index = s.sideApps.apps.firstIndex(where: { $0.id == id }) else { return }
                        s.sideApps.apps[index].usesPhoneLayout = on
                    }
                })
    }

    private func remove(_ id: UUID) {
        settings.update { $0.sideApps.apps.removeAll { $0.id == id } }
    }
}
