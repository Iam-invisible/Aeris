import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// The downloads button accepts dropped images and shows a progress ring while
/// files are in flight. Clicking it (or Window ▸ Downloads) opens the downloads list.
struct DownloadsButton: View {
    let model: BrowserWindowModel
    let manager = DownloadManager.shared
    @State private var hovering = false

    var body: some View {
        @Bindable var model = model
        Group {
            Button { model.showsDownloads.toggle() } label: {
                ZStack {
                    if let fraction = manager.overallFraction {
                        Circle().stroke(Color.primary.opacity(0.12), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: max(fraction, 0.04))
                            .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.25), value: fraction)
                    }
                    if manager.overallFraction == nil {
                        WispIconView(.downloads, size: 15)
                    } else {
                        Image(systemName: "arrow.down").font(.system(size: 9, weight: .semibold))
                    }
                }
                .frame(width: 18, height: 18)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.08 : 0)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .onHover { hovering = $0 }
            .wispHelp(model.settings.shortcuts.hint("Downloads", for: .downloads))
            .accessibilityLabel("Downloads")
            .imageDownloadTarget(model)
            .wispPopover(isPresented: $model.showsDownloads, placement: model.settings.settings.layout.isSidebar ? .above : .below) {
                DownloadsPanel(manager: manager, settings: model.settings,
                               namesFiles: model.assistantMode(.downloadNames) != .off && model.assistantIsAvailable)
            }
            .transition(.scale.combined(with: .opacity))
        }
    }
}

struct DownloadsPanel: View {
    let manager: DownloadManager
    let settings: SettingsStore
    /// The assistant is on and can suggest names for files like "f8a7c9e2.pdf".
    var namesFiles = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Downloads").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Clear") { manager.clearInactive() }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
                    .disabled(manager.items.allSatisfy(\.isActive))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            WispDivider()
            if manager.items.isEmpty {
                Text("No downloads")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(manager.items) { item in
                            DownloadRow(item: item, manager: manager,
                                        namesFiles: namesFiles && item.allowsNaming(settings.settings.privacy))
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 360)
            }
            WispDivider()
            Button {
                NSWorkspace.shared.open(FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0])
            } label: {
                Label("Open Downloads Folder", systemImage: "folder").font(.system(size: 12))
            }
            .buttonStyle(.wispText)
            .padding(10)
        }
        .frame(width: 320)
    }
}

private struct DownloadRow: View {
    let item: DownloadItem
    let manager: DownloadManager
    let namesFiles: Bool
    @State private var hovering = false
    @State private var naming = Naming.idle

    private enum Naming: Equatable { case idle, thinking, suggested(String), failed(String) }

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 32, height: 32)
                .opacity(item.state == .finished || item.isActive ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 3) {
                BreezeText(item.filename, animatesChanges: item.renamedFrom != nil)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if item.isActive {
                    if let fraction = item.fraction {
                        ProgressView(value: fraction).controlSize(.small)
                    } else {
                        ProgressView().progressViewStyle(.linear).controlSize(.small)
                    }
                }
                Text(status)
                    .font(.system(size: 11))
                    .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .lineLimit(1)
                namingView
            }
            Spacer(minLength: 4)
            if item.isActive {
                rowButton("xmark.circle.fill", help: "Cancel") { item.cancel() }
            } else if item.canRetry {
                rowButton("arrow.clockwise.circle.fill", help: "Try again") { manager.retry(item) }
            } else if item.state == .finished {
                if canSuggestName, naming == .idle {
                    rowButton("sparkles", help: "Suggest a better name") { suggestName() }
                }
                rowButton("magnifyingglass.circle.fill", help: "Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([item.destination])
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.primary.opacity(hovering ? 0.06 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { openFile() }
        .onDrag {
            guard item.state == .finished else { return NSItemProvider() }
            return NSItemProvider(contentsOf: item.destination) ?? NSItemProvider()
        }
        .wispContextMenu {
            Button("Open") { openFile() }.disabled(item.state != .finished)
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.destination]) }
                .disabled(item.state != .finished)
            if let source = item.sourceURL {
                Button("Copy Address") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(source.absoluteString, forType: .string)
                }
            }
            WispMenuDivider()
            if item.canRetry {
                Button("Try Again") { manager.retry(item) }
            }
            if item.isActive {
                Button("Cancel") { item.cancel() }
            } else {
                Button("Remove from List") { manager.remove(item) }
            }
        }
    }

    private var canSuggestName: Bool {
        namesFiles && FileManager.default.fileExists(atPath: item.destination.path)
            && DownloadNaming.looksMachineMade(item.filename)
    }

    @ViewBuilder
    private var namingView: some View {
        switch naming {
        case .idle:
            if let previous = item.renamedFrom {
                HStack(spacing: 6) {
                    Text("Renamed from \(previous)").lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                    Button("Undo") { manager.undoRename(item) }.buttonStyle(.wispText)
                }
                .font(.system(size: 11))
            }
        case .thinking:
            WispThinking("Thinking of a name…", size: .small)
        case .suggested(let name):
            HStack(spacing: 6) {
                BreezeText(name, animatesOnAppear: true)
                    .font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Button("Rename") {
                    naming = manager.rename(item, to: name, undoable: true) ? .idle : .failed("A file with that name already exists.")
                }
                .buttonStyle(.wispText)
                Button("Keep") { naming = .idle }.buttonStyle(.wispText)
            }
            .font(.system(size: 11))
        case .failed(let message):
            Text(message).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    private func suggestName() {
        naming = .thinking
        Task {
            do {
                if let name = try await DownloadNamer.suggestion(for: item.filename, pageTitle: item.pageTitle,
                                                                 host: item.sourceURL?.host()) {
                    naming = .suggested(name)
                } else {
                    naming = .failed("No better name came to mind.")
                }
            } catch {
                naming = .failed(TabTidier.message(for: error))
            }
        }
    }

    private var icon: NSImage {
        if item.state == .finished, FileManager.default.fileExists(atPath: item.destination.path) {
            return NSWorkspace.shared.icon(forFile: item.destination.path)
        }
        return NSWorkspace.shared.icon(for: .init(filenameExtension: item.destination.pathExtension) ?? .data)
    }

    private var isError: Bool {
        if case .failed = item.state { return true }
        return false
    }

    private var status: String {
        let formatter = ByteCountFormatStyle(style: .file)
        switch item.state {
        case .downloading:
            let done = item.completedBytes.formatted(formatter)
            return item.totalBytes > 0 ? "\(done) of \(item.totalBytes.formatted(formatter))" : done
        case .finished:
            if !FileManager.default.fileExists(atPath: item.destination.path) { return "Moved or deleted" }
            return item.totalBytes > 0 ? item.totalBytes.formatted(formatter) : "Done"
        case .failed(let message):
            return "Failed: \(message)"
        case .cancelled:
            return "Cancelled"
        }
    }

    private func openFile() {
        guard item.state == .finished else { return }
        NSWorkspace.shared.open(item.destination)
    }

    private func rowButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15)).symbolRenderingMode(.hierarchical)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .wispHelp(help)
    }
}
