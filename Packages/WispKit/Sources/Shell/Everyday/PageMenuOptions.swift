import BrowserCore
import DesignSystem
import SwiftUI

/// Only built-in page actions are configurable. Site-provided menus stay with the site.
struct PageMenuOptions: View {
    let settings: SettingsStore
    private static let sections = [
        ("Links", ["Open Link in New Tab", "Open Link in Peek", "Open Link in Split View", "Copy Link",
                   "Download Linked File", "Schedule Download…", "Share Link"]),
        ("Page", ["Back", "Forward", "Reload", "Share Page", "Print…", "Inspect Element"]),
        ("Images", ["Open Image in New Tab", "Save Image", "Copy Image", "Copy Image Address", "Share Image"]),
        ("Selection", ["Copy", "Look Up", "Search", "Share"])
    ]

    static func visible(_ items: [WispMenuItem], hidden: Set<String>) -> [WispMenuItem] {
        guard !hidden.isEmpty else { return items }
        var result: [WispMenuItem] = []
        var gap = false
        for item in items {
            if case .separator = item.kind { gap = !result.isEmpty; continue }
            let key = item.title.hasPrefix("Look Up “") ? "Look Up" :
                item.title.hasPrefix("Search ") && item.title.contains(" for “") ? "Search" : item.title
            guard !hidden.contains(key) else { continue }
            if gap { result.append(.separator); gap = false }
            result.append(item)
        }
        return result
    }

    var body: some View {
        HStack {
            Label("Right-click menu", systemImage: "cursorarrow.click.2").wispTitleFont(17)
            Spacer()
            Button("Show all") { settings.update { $0.hiddenPageActions = [] } }
        }
        Text("Choose which \(Brand.name) commands appear when you right-click a web page.").foregroundStyle(.secondary)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.sections.indices, id: \.self) { index in
                    let section = Self.sections[index]
                    Text(section.0).font(.headline).foregroundStyle(.secondary)
                    ForEach(section.1, id: \.self) { name in
                        Toggle(name, isOn: Binding(get: { !settings.settings.hiddenPageActions.contains(name) },
                            set: { show in
                                settings.update {
                                    if show { $0.hiddenPageActions.remove(name) } else { $0.hiddenPageActions.insert(name) }
                                }
                            }))
                    }
                    Divider()
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 340)
    }
}
