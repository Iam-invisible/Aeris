import AppKit
import BrowserCore
import DesignSystem
import Extensions
import SwiftUI
import WebEngine

/// Where a window's "Add to Wisp" install is.
@MainActor
enum ExtensionInstallState {
    /// Downloading and checking the package.
    case preparing(id: String)
    /// Waiting for the user to allow what it asks for.
    case confirming(ExtensionsService.PreparedInstall, isFirst: Bool)
    case installing(id: String)
    case failed(String)

    var storeID: String? {
        switch self {
        case .preparing(let id), .installing(let id): id
        case .confirming(let prepared, _): prepared.id
        case .failed: nil
        }
    }
}

extension BrowserWindowModel {
    /// Downloads an extension from the Chrome Web Store and asks the user to allow it.
    func installExtension(fromStore id: String) {
        guard let extensions, extensionInstall == nil else { return }
        let isFirst = WebProfile.extensionController == nil
        extensionInstall = .preparing(id: id)
        Task {
            do {
                let prepared = try await extensions.prepareWebStoreInstall(id: id)
                extensionInstall = .confirming(prepared, isFirst: isFirst)
            } catch {
                extensionInstall = .failed(error.localizedDescription)
            }
        }
    }

    func confirmExtensionInstall() {
        guard let extensions, case .confirming(let prepared, _) = extensionInstall else { return }
        extensionInstall = .installing(id: prepared.id)
        Task {
            await extensions.finishInstall(prepared)
            if let problem = extensions.problems[prepared.id], extensions.contexts[prepared.id] == nil {
                extensionInstall = .failed(problem)
            } else {
                extensionInstall = nil
            }
        }
    }

    func cancelExtensionInstall() {
        if case .confirming(let prepared, _) = extensionInstall { extensions?.discard(prepared) }
        extensionInstall = nil
    }

    var isConfirmingExtensionInstall: Bool {
        if case .confirming = extensionInstall { true } else { false }
    }

    var extensionInstallError: String? {
        if case .failed(let message) = extensionInstall { message } else { nil }
    }

    /// The Chrome Web Store extension the shown page is about, if any.
    var storeExtensionID: String? {
        guard !isPrivate, extensions != nil else { return nil }
        return ChromeWebStore.extensionID(from: selectedTab?.url)
    }
}

/// A floating pill on Chrome Web Store extension pages: "Add to Wisp", or "In Wisp" once installed.
/// It's ours, not a change to Google's page, so nothing is injected into the store.
struct ExtensionStoreChip: View {
    let model: BrowserWindowModel
    let id: String

    var body: some View {
        let installed = model.extensions?.isInstalled(id) ?? false
        let busy = model.extensionInstall?.storeID == id
        HStack(spacing: 8) {
            Image(systemName: "puzzlepiece.extension.fill")
                .font(.system(size: 12, weight: .semibold))
                .opacity(0.7)
            if installed {
                Text("In \(Brand.name)").font(.system(size: 12.5, weight: .medium))
                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).opacity(0.7)
            } else if busy {
                ProgressView().controlSize(.mini)
                Text("Adding…").font(.system(size: 12.5, weight: .medium)).opacity(0.7)
            } else {
                Text("Chrome extension").font(.system(size: 12.5, weight: .medium))
                Button("Add to \(Brand.name)") { model.installExtension(fromStore: id) }
                    .buttonStyle(.wispPillAction)
            }
        }
        .wispPagePill(trailing: installed || busy ? 14 : 6)
        .accessibilityElement(children: .contain)
    }
}

/// Asks before installing: what the extension is and what it will be able to do.
struct ExtensionInstallSheet: View {
    let model: BrowserWindowModel
    let prepared: ExtensionsService.PreparedInstall
    let isFirst: Bool

    var body: some View {
        let lines = prepared.permissionLines
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ExtensionIcon(image: prepared.icon(size: 48), size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add “\(prepared.name)”?").font(.headline)
                    Text("Version \(prepared.version)").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            if lines.isEmpty {
                Text("It doesn't need any special access.").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("It will be able to:").font(.system(size: 13, weight: .medium))
                    ForEach(lines, id: \.self) { line in
                        Label(line, systemImage: "checkmark.circle")
                            .font(.system(size: 13))
                    }
                }
            }
            if isFirst {
                Text("Pages that are already open will use it after you reload them.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.cancelExtensionInstall() }
                    .keyboardShortcut(.cancelAction)
                Button("Add extension") { model.confirmExtensionInstall() }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

/// An extension's icon, or a puzzle piece when it has none.
struct ExtensionIcon: View {
    let image: NSImage?
    let size: CGFloat

    var body: some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Image(systemName: "puzzlepiece.extension")
                .font(.system(size: size * 0.6))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }
}
