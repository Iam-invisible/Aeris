import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Appearance: tab layout, light or dark, Lightweight Mode and animations.
struct AppearanceSettingsPane: View {
    let settings: SettingsStore

    var body: some View {
        let theme = WispTheme.space(settings.settings.spaces.first?.color ?? .breeze)
        Form {
            Section {
                LayoutPicker(selection: Binding(get: { settings.settings.layout }, set: { layout in
                    withMotion(settings.settings.motion) { settings.update { $0.layout = layout } }
                }), theme: theme, cardWidth: 104)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                if settings.settings.layout.isSidebar {
                    Toggle("Compact sidebar", isOn: Binding(get: { settings.settings.compactSidebar }, set: { on in
                        withMotion(settings.settings.motion) { settings.update { $0.compactSidebar = on } }
                    }))
                }
            } header: {
                Text("Tab layout")
            } footer: {
                if settings.settings.layout.isSidebar {
                    Text("Compact sidebar shows each tab as its icon in a slim strip; point at one for its title.")
                }
            }
            PolishSettings(settings: settings)
            Section("Light or dark") {
                AppearancePicker(selection: settings.binding(\.appearance), accent: theme.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            Section {
                Toggle("Paper for each place", isOn: settings.binding(\.placeLooks))
            } header: {
                Text("Places")
            } footer: {
                Text("Study Spaces sit on lined paper, Dev Spaces on graph paper and Everyday on plain paper, with a highlighter on the tab you're on. Off: the classic glass look. Pick a Space's place from its menu.")
            }
            Section {
                Toggle("Borderless", isOn: Binding(get: { settings.settings.borderless }, set: { on in
                    withMotion(settings.settings.motion) { settings.update { $0.borderless = on } }
                }))
            } header: {
                Text("Window")
            } footer: {
                Text("The page fills the window, edge to edge, with no margin or rounded corners around it.")
            }
            Section {
                Toggle("Lightweight Mode", isOn: settings.binding(\.lightweightMode))
                WispMenuPicker("Animations", selection: settings.binding(\.motion), options: Array(MotionPreset.allCases)) { $0.displayName }
                MotionPreview(preset: settings.settings.motion, accent: theme.accent)
            } header: {
                Text("Look & motion")
            } footer: {
                Text("Lightweight Mode turns off glass, blur and shadows to save memory and battery. Animations always follow the system's Reduce Motion setting.")
            }
        }
        .formStyle(.wisp)
    }
}
