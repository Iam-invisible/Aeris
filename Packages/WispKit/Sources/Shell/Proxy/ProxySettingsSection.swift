import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Privacy ▸ Proxy: one row for the Spaces that share cookies (and private windows), and one for each
/// Space with its own cookies, since WebKit sets a proxy per website data store.
struct ProxySettingsSection: View {
    let settings: SettingsStore
    @State private var editing: Target?

    /// Whose proxy the editor is changing: a Space with its own cookies, or the shared one (nil).
    struct Target: Identifiable {
        let spaceID: UUID?
        let title: String
        let current: ProxyServer?
        var id: String { spaceID?.uuidString ?? "shared" }
    }

    var body: some View {
        let current = settings.settings
        let shared = current.spacesUsingSharedProxy
        let own = current.spaces.filter(\.isolatesData)
        Section {
            row(title: own.isEmpty ? "All Spaces and private windows" : "Shared Spaces and private windows",
                detail: own.isEmpty ? nil : Self.names(shared), badge: nil,
                target: Target(spaceID: nil, title: "shared Spaces and private windows", current: current.proxy))
            ForEach(own) { space in
                row(title: space.name, detail: "Own cookies and logins", badge: space,
                    target: Target(spaceID: space.id, title: "\u{201C}\(space.name)\u{201D}", current: space.proxy))
            }
        } header: {
            Text("Proxy")
        } footer: {
            Text(own.isEmpty
                 ? "Send pages through a SOCKS5 or HTTP proxy, or Tor Browser. To give one Space a proxy of its own, create a Space that keeps its own cookies and logins. If a proxy can't be reached, pages don't open rather than going around it."
                 : "Each Space with its own cookies can have its own proxy. If a proxy can't be reached, pages don't open rather than going around it.")
        }
        .wispSheet(item: $editing) { target in
            ProxyEditorSheet(title: target.title, current: target.current) { server, password in
                save(server, password: password, for: target)
            }
        }
    }

    private func row(title: String, detail: String?, badge: Space?, target: Target) -> some View {
        HStack(spacing: 10) {
            if let badge { SpaceBadge(space: badge, size: 22) }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1)
                Text(target.current?.summary ?? "Off, pages go direct")
                    .font(.caption)
                    .foregroundStyle(target.current == nil ? Color.secondary : .primary)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Button(target.current == nil ? "Set Up…" : "Change…") { editing = target }
                .fixedSize()
        }
    }

    private func save(_ server: ProxyServer?, password: String, for target: Target) {
        if let old = target.current { ProxyPasswords.delete(old.id) }
        var server = server
        if let saved = server, !password.isEmpty, !ProxyPasswords.save(password, for: saved.id) {
            server?.hasPassword = false
        }
        settings.update { settings in
            if let spaceID = target.spaceID {
                guard let index = settings.spaces.firstIndex(where: { $0.id == spaceID }) else { return }
                settings.spaces[index].proxy = server
            } else {
                settings.proxy = server
            }
        }
    }

    /// "Home, Work and 3 more".
    static func names(_ spaces: [Space]) -> String {
        let names = spaces.map(\.name)
        switch names.count {
        case 0: return "No Spaces"
        case 1...3: return ListFormatter.localizedString(byJoining: names)
        default: return names.prefix(2).joined(separator: ", ") + " and \(names.count - 2) more"
        }
    }
}
