import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Search: the search engine, its suggestions, and bangs.
struct SearchSettingsPane: View {
    let settings: SettingsStore

    var body: some View {
        Form {
            Section {
                WispMenuPicker("Search engine", selection: settings.binding(\.searchEngine), options: Array(SearchEngine.allCases)) { $0.displayName }
                Toggle("Show search engine suggestions", isOn: settings.binding(\.searchSuggestionsEnabled))
                Toggle("Answer times, units and currencies as you type", isOn: settings.binding(\.conveniences.inlineAnswers))
            } header: {
                Text("Command bar")
            } footer: {
                Text("Suggestions send what you type in the command bar to your search engine. They're never used in private windows. History and bookmark matches always stay on your Mac. Answers are worked out on your Mac; currency rates come from the European Central Bank once a day.")
            }
            BangsSettingsSection(settings: settings)
        }
        .formStyle(.wisp)
    }
}
