import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Links from other apps: where they open by default, and rules that send a site to a Space.
struct LinkRoutingSettingsSection: View {
    let settings: SettingsStore
    @State private var newHost = ""
    @State private var newSpaceID: UUID?

    var body: some View {
        let spaces = settings.settings.spaces
        Section {
            WispMenuPicker("Open links", selection: settings.binding(\.externalLinks), options: Array(ExternalLinkTarget.allCases)) { $0.displayName }
            ForEach(settings.settings.linkRoutingRules) { rule in
                HStack {
                    Text(rule.host).lineLimit(1)
                    Spacer()
                    WispMenuPicker("Space for \(rule.host)", selection: spaceBinding(for: rule.id),
                                   options: spaces.map(\.id), layout: .compact) { id in
                        spaces.first { $0.id == id }?.name ?? "Space"
                    }
                    .fixedSize()
                    Button {
                        settings.update { $0.linkRoutingRules.removeAll { $0.id == rule.id } }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .accessibilityLabel("Remove rule for \(rule.host)")
                    .buttonStyle(.wispText)
                    .wispHelp("Remove rule")
                }
            }
            if spaces.count > 1 {
                HStack {
                    TextField("Site, like github.com", text: $newHost)
                        .wispField()
                        .onSubmit(addRule)
                    WispMenuPicker("Space", selection: Binding(get: { newSpaceID ?? spaces.first?.id ?? Space.home.id },
                                                               set: { newSpaceID = $0 }),
                                   options: spaces.map(\.id), layout: .compact) { id in
                        spaces.first { $0.id == id }?.name ?? "Space"
                    }
                    .fixedSize()
                    Button("Add", action: addRule)
                        .disabled(LinkRoutingRule.normalizedHost(newHost) == nil)
                }
            }
        } header: {
            Text("Links from other apps")
        } footer: {
            Text(spaces.count > 1
                 ? "A mini window is a small window you can read and close, or move into a tab with ⌘O. Rules send a site's links to a Space, including its subdomains."
                 : "A mini window is a small window you can read and close, or move into a tab with ⌘O. Make a second Space to send some sites' links there.")
        }
    }

    private func spaceBinding(for id: UUID) -> Binding<UUID> {
        Binding(get: { settings.settings.linkRoutingRules.first { $0.id == id }?.spaceID ?? Space.home.id },
                set: { space in
                    settings.update { current in
                        if let index = current.linkRoutingRules.firstIndex(where: { $0.id == id }) {
                            current.linkRoutingRules[index].spaceID = space
                        }
                    }
                })
    }

    private func addRule() {
        guard let host = LinkRoutingRule.normalizedHost(newHost),
              let space = newSpaceID ?? settings.settings.spaces.first?.id else { return }
        settings.update { current in
            current.linkRoutingRules.removeAll { $0.host == host }
            current.linkRoutingRules.append(LinkRoutingRule(host: host, spaceID: space))
        }
        newHost = ""
    }
}
