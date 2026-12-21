import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Search ▸ Bangs: your own bangs, and the built-in ones to look through.
struct BangsSettingsSection: View {
    let settings: SettingsStore
    @State private var trigger = ""
    @State private var name = ""
    @State private var template = ""
    @State private var query = ""

    var body: some View {
        Section {
            FeatureToggle(settings: settings, feature: .bangs,
                          more: "Type a bang before or after your search in the command bar: \"!yt lo-fi\" searches YouTube. Typing just \"!w\" lists matching bangs.")
        }
        if settings.settings.isEnabled(.bangs) {
            Section {
                ForEach(settings.settings.customBangs) { bang in
                    LabeledContent {
                        Button("Remove") { settings.update { $0.customBangs.removeAll { $0.trigger == bang.trigger } } }
                            .buttonStyle(.wispLink)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("!\(bang.trigger)  \(bang.name)")
                            Text(bang.template).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                HStack {
                    TextField("Bang", text: $trigger, prompt: Text("!docs")).wispField().frame(width: 80)
                    TextField("Name", text: $name, prompt: Text("Team docs")).wispField().frame(width: 120)
                    TextField("Address", text: $template, prompt: Text("https://example.com/search?q=%s")).wispField()
                    Button("Add", action: add).disabled(newBang == nil)
                }
                .labelsHidden()
            } header: {
                Text("Your bangs")
            } footer: {
                Text("Put %s in the address where the search goes. Yours win over built-in bangs with the same name.")
            }
            Section("Built-in bangs") {
                WispSearchField("Search bangs", text: $query)
                let words = query.lowercased()
                let shown = BangCatalog.builtIn.filter {
                    words.isEmpty || $0.trigger.contains(words) || $0.name.lowercased().contains(words)
                }
                ForEach(shown) { bang in
                    LabeledContent("!\(bang.trigger)", value: bang.name)
                }
            }
        }
    }

    private var newBang: Bang? {
        let bang = Bang(trigger: trigger, name: name, template: template)
        return bang.isValid ? bang : nil
    }

    private func add() {
        guard let bang = newBang else { return }
        settings.update { settings in
            settings.customBangs.removeAll { $0.trigger == bang.trigger }
            settings.customBangs.append(bang)
        }
        trigger = ""
        name = ""
        template = ""
    }
}
