import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Tabs: Control-Tab, archiving and Peek.
struct TabsSettingsPane: View {
    let settings: SettingsStore

    var body: some View {
        Form {
            Section {
                WispMenuPicker("Control-Tab switches to", selection: settings.binding(\.ctrlTabBehavior), options: Array(CtrlTabBehavior.allCases)) { $0.displayName }
                WispMenuPicker("Archive unused tabs", selection: settings.binding(\.autoArchive), options: Array(AutoArchiveTimeout.allCases)) { $0.displayName }
                Toggle("Open links from pinned tabs in Peek", isOn: settings.binding(\.peekFromPinnedTabs))
                Toggle("Peek a link when you press and hold it", isOn: settings.binding(\.conveniences.peekOnLongPress))
            } header: {
                Text("Tabs & Peek")
            } footer: {
                Text("Archived tabs close by themselves and stay in History ▸ Archived Tabs for 30 days. Pinned tabs and tabs on screen are never archived. Shift-click any link, or press and hold it, to open it in Peek. ⌘↩ keeps it as a tab.")
            }
        }
        .formStyle(.wisp)
    }
}
