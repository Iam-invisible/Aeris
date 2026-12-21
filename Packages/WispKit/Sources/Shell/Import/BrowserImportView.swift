import AppKit
import BrowserCore
import Extensions
import Import
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// Pick a browser, a profile and what to bring over, then import. Used in setup and Settings ▸ Import.
struct BrowserImportView: View {
    @Bindable var importer: BrowserImportModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            browserList
            if let browser = importer.selectedBrowser {
                options(for: browser)
            }
            status
            extensionsSection
            HStack {
                Button("Import a bookmarks file…", action: chooseFile)
                    .buttonStyle(.wispLink)
                    .wispHelp("A bookmarks file exported from any browser, like Safari's File ▸ Export ▸ Bookmarks")
                Spacer()
                Button(action: importer.startImport) {
                    Text(importer.phase == .reading ? "Importing…" : "Import")
                        .frame(minWidth: 70)
                }
                .buttonStyle(.wispPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(!importer.canImport)
            }
        }
        .onAppear { if importer.browsers.isEmpty { importer.refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Coming back from System Settings after allowing Full Disk Access.
            if importer.selectedBrowser?.needsFullDiskAccess == true { importer.refresh() }
        }
        .extensionConfirmation(importer)
    }

    @ViewBuilder
    private var browserList: some View {
        if importer.browsers.isEmpty {
            HStack(spacing: 8) {
                if importer.isDetecting {
                    ProgressView().controlSize(.small)
                    Text("Looking for browsers…").foregroundStyle(.secondary)
                } else {
                    Text("No other browsers found on this Mac.").foregroundStyle(.secondary)
                }
            }
        } else {
            WispFlowLayout(spacing: 8) {
                ForEach(importer.browsers) { browser in
                    BrowserChoice(browser: browser, isSelected: importer.selectedBrowserID == browser.id) {
                        importer.selectedBrowserID = browser.id
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func options(for browser: DetectedBrowser) -> some View {
        if browser.needsFullDiskAccess {
            VStack(alignment: .leading, spacing: 8) {
                Label("macOS keeps \(browser.name)'s bookmarks and history private until you allow \(Brand.name) Full Disk Access.",
                      systemImage: "lock")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open System Settings", action: importer.openFullDiskAccessSettings)
                    Button("Check again", action: importer.refresh)
                }
                Text("Turn on \(Brand.name) in the list, then come back. If it still can't read \(browser.name), quit and reopen \(Brand.name). Or skip this and import a bookmarks file instead.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if browser.profiles.count > 1 {
                    HStack(spacing: 8) {
                        Text("Profile")
                        WispMenuPicker("Profile", selection: Binding(get: { importer.selectedProfile?.id ?? "" },
                                                                     set: { importer.selectedProfileID = $0 }),
                                       options: browser.profiles.map(\.id), layout: .compact) { id in
                            browser.profiles.first { $0.id == id }?.name ?? id
                        }
                    }
                }
                HStack(spacing: 16) {
                    ForEach(ImportKind.allCases.filter { browser.kinds.contains($0) }) { kind in
                        Toggle(label(for: kind, in: browser), isOn: Binding(
                            get: { importer.kinds.contains(kind) },
                            set: { on in if on { importer.kinds.insert(kind) } else { importer.kinds.remove(kind) } }))
                    }
                }
                .toggleStyle(.wispCheckbox)
            }
        }
    }

    private func label(for kind: ImportKind, in browser: DetectedBrowser) -> String {
        kind == .tabs && browser.family == .arc ? "Spaces and tabs" : kind.displayName
    }

    @ViewBuilder
    private var status: some View {
        switch importer.phase {
        case .idle:
            EmptyView()
        case .reading:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading \(importer.selectedBrowser?.name ?? "the file")…").foregroundStyle(.secondary)
            }
        case .done(let summary):
            Label(summary.sentence, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var extensionsSection: some View {
        if !importer.foundExtensions.isEmpty || !importer.extensionProblems.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                if !importer.foundExtensions.isEmpty {
                    Text("Extensions from \(importer.selectedBrowser?.name ?? "there")")
                        .font(.system(size: 12, weight: .semibold))
                    ForEach(importer.foundExtensions) { found in
                        Toggle(found.name, isOn: Binding(
                            get: { importer.chosenExtensions.contains(found.id) },
                            set: { on in
                                if on { importer.chosenExtensions.insert(found.id) } else { importer.chosenExtensions.remove(found.id) }
                            }))
                        .toggleStyle(.wispCheckbox)
                    }
                    HStack {
                        extensionProgress
                        Spacer()
                        Button("Add from Chrome Web Store…", action: importer.prepareChosenExtensions)
                            .disabled(importer.chosenExtensions.isEmpty || isBusyWithExtensions)
                    }
                }
                ForEach(importer.extensionProblems, id: \.self) { problem in
                    Text(problem).font(.caption).foregroundStyle(.orange)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
        }
    }

    private var isBusyWithExtensions: Bool {
        switch importer.extensionPhase {
        case .preparing, .installing, .confirming: true
        default: false
        }
    }

    @ViewBuilder
    private var extensionProgress: some View {
        switch importer.extensionPhase {
        case .preparing(let done, let total):
            ProgressView(value: Double(done), total: Double(max(total, 1))).frame(width: 120)
            Text("Downloading \(done) of \(total)…").font(.caption).foregroundStyle(.secondary)
        case .installing:
            ProgressView().controlSize(.small)
        case .done(let count) where count > 0:
            Text(count == 1 ? "Added 1 extension." : "Added \(count) extensions.").font(.caption).foregroundStyle(.secondary)
        default:
            EmptyView()
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.html]
        panel.message = "Choose a bookmarks file exported from another browser."
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importer.importBookmarksFile(url)
    }
}

/// A browser's icon and name; click to choose it.
private struct BrowserChoice: View {
    let browser: DetectedBrowser
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 8) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 22, height: 22)
                Text(browser.name).lineLimit(1).fixedSize()
            }
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(TintShapeStyle.tint.opacity(0.16)) : AnyShapeStyle(Color.primary.opacity(0.04))))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(browser.name)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var icon: NSImage {
        if let id = browser.bundleIdentifier, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(systemSymbolName: "globe", accessibilityDescription: nil) ?? NSImage()
    }
}
