import BrowserCore
import DesignSystem
import Network
import SwiftUI
import WebEngine

/// Sets up the proxy for one Space with its own cookies, or for the shared Spaces and private windows:
/// the kind, server, port, an optional username and password, a Tor Browser shortcut, and a Test button.
struct ProxyEditorSheet: View {
    /// Whose proxy this is, for the title ("“Work”", "Shared Spaces and private windows").
    let title: String
    let current: ProxyServer?
    /// Saves the new proxy (nil: none) and its password, which goes to the Keychain.
    let save: (ProxyServer?, String) -> Void
    @Environment(\.wispDismiss) private var dismiss
    @State private var kind: ProxyServer.Kind
    @State private var host: String
    @State private var port: String
    @State private var username: String
    @State private var password = ""
    @State private var loadedPassword = false
    @State private var testing = false
    @State private var check: ProxyCheck?
    /// Fixed for the sheet's life, so the draft doesn't look changed on every redraw (which would clear Test's result).
    @State private var draftID: UUID

    init(title: String, current: ProxyServer?, save: @escaping (ProxyServer?, String) -> Void) {
        self.title = title
        self.current = current
        self.save = save
        _kind = State(initialValue: current?.kind ?? .socks5)
        _host = State(initialValue: current?.host ?? "")
        _port = State(initialValue: current.map { String($0.port) } ?? "")
        _username = State(initialValue: current?.username ?? "")
        _draftID = State(initialValue: current?.id ?? UUID())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Proxy for \(title)").wispTitleFont(15)
                Text("Pages here, their icons and search suggestions go through this server.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            WispSegmentedPicker(selection: $kind, options: ProxyServer.Kind.allCases) { $0.displayName }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Server").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    HStack(spacing: 6) {
                        TextField("Server", text: $host, prompt: Text("proxy.example.com"))
                            .wispField()
                            .onSubmit(readPasted)
                            .onChange(of: host) { _, text in if text.contains("://") || text.contains("@") { readPasted() } }
                        TextField("Port", text: $port, prompt: Text(String(selectedKind.defaultPort)))
                            .wispField()
                            .frame(width: 64)
                    }
                }
                GridRow {
                    Text("Username").foregroundStyle(.secondary)
                    TextField("Username", text: $username, prompt: Text("Optional")).wispField()
                }
                GridRow {
                    Text("Password").foregroundStyle(.secondary)
                    SecureField("Password", text: $password, prompt: Text("Optional")).wispField()
                }
            }
            Button("Use Tor Browser") { useTorBrowser() }
                .buttonStyle(.wispLink)
                .wispHelp("Send pages through Tor Browser's Tor connection. Tor Browser has to be open.")
            if let problem = problem, !host.isEmpty {
                Text(problem).font(.caption).foregroundStyle(.orange)
            } else if let check {
                Label(check.message, systemImage: check.isSuccess ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(check.isSuccess ? Color.green : .orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if server?.isTorBrowser == true {
                Text("Tor Browser has to be open for pages here to load. Sites can still tell this is \(Brand.name), not Tor Browser, so it hides where you are, not who you are.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if current != nil {
                    Button("Turn Off", role: .destructive) {
                        save(nil, "")
                        dismiss()
                    }
                    .buttonStyle(.wispDestructive)
                }
                Spacer()
                if testing {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Test") { Task { await test() } }.disabled(server == nil)
                }
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard var server else { return }
                    server.id = UUID() // a new Keychain item, and WebKit sees a change even if only the password did
                    save(server, password)
                    dismiss()
                }
                .buttonStyle(.wispPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(server == nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .task { await loadPassword() }
        .onChange(of: server) { check = nil }
    }

    private var selectedKind: ProxyServer.Kind { kind }

    private var portNumber: Int? {
        let text = port.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? selectedKind.defaultPort : Int(text)
    }

    private var problem: String? {
        ProxyServer.problem(host: host, port: portNumber)
    }

    /// What Save would store (Save gives it a new id).
    private var server: ProxyServer? {
        guard problem == nil, let portNumber else { return nil }
        return ProxyServer(id: draftID, kind: selectedKind, host: host.trimmingCharacters(in: .whitespaces),
                           port: portNumber, username: username.trimmingCharacters(in: .whitespaces),
                           hasPassword: !password.isEmpty)
    }

    /// A pasted "socks5://user:pass@host:1080" fills every field.
    private func readPasted() {
        guard let parsed = ProxyServer.parse(host, defaultKind: selectedKind) else { return }
        kind = parsed.server.kind
        host = parsed.server.host
        port = String(parsed.server.port)
        if !parsed.server.username.isEmpty { username = parsed.server.username }
        if let secret = parsed.password { password = secret }
    }

    private func useTorBrowser() {
        let tor = ProxyServer.torBrowser()
        kind = tor.kind
        host = tor.host
        port = String(tor.port)
        username = ""
        password = ""
    }

    private func loadPassword() async {
        guard !loadedPassword, let current, current.hasPassword else { return }
        loadedPassword = true
        password = await ProxyPasswords.password(for: current.id) ?? ""
    }

    /// Loads a small page through exactly the configuration pages would use.
    private func test() async {
        guard let server else { return }
        testing = true
        defer { testing = false }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.proxyConfigurations = [WebProfile.proxyConfiguration(for: server, password: password)]
        configuration.timeoutIntervalForRequest = 12
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        do {
            let (_, response) = try await session.data(from: ProxyCheck.testURL)
            check = ProxyCheck.result(status: (response as? HTTPURLResponse)?.statusCode, errorCode: nil)
        } catch {
            check = ProxyCheck.result(status: nil, errorCode: (error as NSError).code)
        }
    }
}
