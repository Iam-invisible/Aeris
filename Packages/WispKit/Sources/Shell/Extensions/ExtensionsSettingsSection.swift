import AppKit
import BrowserCore
import Extensions
import DesignSystem
import SwiftUI

/// Settings ▸ Extensions: what's installed, turning each on or off, where it may run, and removing it.
struct ExtensionsSettingsSection: View {
    let service: ExtensionsService
    /// Opens a page in a browser window (the store, an extension's options).
    let openURL: (URL) -> Void
    @State private var isChecking = false

    var body: some View {
        Section {
            if service.records.isEmpty {
                Text("Open an extension's page in the Chrome Web Store, then click Add to \(Brand.name).")
                    .foregroundStyle(.secondary)
            }
            ForEach(service.records) { record in
                ExtensionSettingsRow(service: service, record: record, openURL: openURL)
            }
            HStack {
                Button("Chrome Web Store") {
                    if let url = URL(string: "https://chromewebstore.google.com/category/extensions") { openURL(url) }
                }
                if service.records.contains(where: \.isFromWebStore) {
                    Button(isChecking ? "Checking…" : "Check for updates") {
                        isChecking = true
                        Task {
                            await service.checkForUpdates(force: true)
                            isChecking = false
                        }
                    }
                    .disabled(isChecking)
                }
                Spacer()
                Button("Load unpacked…", action: loadUnpacked)
                    .wispHelp("For developers: load an extension from a folder on your Mac")
            }
        } header: {
            Text("Extensions")
        } footer: {
            Text("Extensions work in every Space. Private windows only get the ones you allow. Store extensions update by themselves; an update that asks for more access waits for you.")
        }
    }

    private func loadUnpacked() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Load"
        panel.message = "Choose the folder that contains the extension's manifest.json."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        Task {
            do {
                let prepared = try await service.prepareFolderInstall(folder)
                let lines = prepared.permissionLines
                var alert = WispAlert("Add “\(prepared.name)”?",
                                      message: lines.isEmpty ? "It doesn't need any special access."
                                        : "It will be able to:\n" + lines.map { "• \($0)" }.joined(separator: "\n"),
                                      actions: [.init("Cancel", role: .cancel), .init("Add extension", role: .primary)])
                alert.image = prepared.icon(size: 64)
                if await WispAlertCenter.run(alert, in: NSApp.keyWindow).action == 1 {
                    await service.finishInstall(prepared)
                } else {
                    service.discard(prepared)
                }
            } catch {
                _ = await WispAlertCenter.run(WispAlert("Couldn't load the extension", message: error.localizedDescription,
                                                        actions: [.init("OK", role: .primary)]), in: NSApp.keyWindow)
            }
        }
    }
}

private struct ExtensionSettingsRow: View {
    let service: ExtensionsService
    let record: ExtensionRecord
    let openURL: (URL) -> Void

    var body: some View {
        let context = service.contexts[record.id]
        // A standard Settings row: the extension on the left, its switch on the right.
        Toggle(isOn: Binding(get: { record.isEnabled },
                             set: { on in Task { await service.setEnabled(record.id, on) } })) {
            HStack(spacing: 10) {
                ExtensionIcon(image: context?.webExtension.icon(for: CGSize(width: 28, height: 28)), size: 28)
                    .opacity(record.isEnabled ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.name).lineLimit(1)
                    Text(details).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    if let problem = service.problems[record.id] {
                        Text(problem).font(.system(size: 11)).foregroundStyle(.orange).lineLimit(2)
                    }
                }
                Spacer()
                WispActionMenu("More for \(record.name)") {
                    Toggle("Show in toolbar", isOn: Binding(get: { record.isPinned },
                                                            set: { service.setPinned(record.id, $0) }))
                    Toggle("Allow in private windows", isOn: Binding(get: { record.allowsPrivateWindows },
                                                                     set: { service.setAllowsPrivateWindows(record.id, $0) }))
                    if let url = context?.optionsPageURL {
                        Button("Options") { openURL(url) }
                    }
                    if case .folder(let folder) = record.source {
                        Button("Reload") { Task { await service.reload(record.id) } }
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                    } else if let url = URL(string: "https://chromewebstore.google.com/detail/\(record.id)") {
                        Button("View in Chrome Web Store") { openURL(url) }
                    }
                    WispMenuDivider()
                    Button("Remove…", role: .destructive, action: confirmRemove)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 22, height: 22)
                }
                .fixedSize()
                .wispHelp("More")
            }
        }
        .toggleStyle(.wisp)
        .accessibilityLabel("\(record.name) on")
    }

    private var details: String {
        var parts = ["Version \(record.version)"]
        if case .folder = record.source { parts.append("unpacked") }
        if record.allowsPrivateWindows { parts.append("private windows") }
        return parts.joined(separator: " · ")
    }

    private func confirmRemove() {
        let alert = WispAlert("Remove “\(record.name)”?", message: "Its settings and the data it saved will be deleted.",
                              actions: [.init("Cancel", role: .cancel), .init("Remove", role: .destructive)])
        let id = record.id
        let service = service
        WispAlertCenter.run(alert, in: NSApp.keyWindow) { response in
            guard response.action == 1 else { return }
            Task { await service.remove(id) }
        }
    }
}
