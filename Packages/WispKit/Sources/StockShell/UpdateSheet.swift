import BrowserCore
import DesignSystem
import SwiftUI

/// Show the release notes and keep progress and retry actions in the same sheet.
struct UpdateSheet: View {
    let prompt: UpdatePrompt
    let updates: AppUpdates
    var window: StockWindow? = nil
    let open: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var state: State = .checking
    @State private var attempt = 0
    @State private var install: Task<Void, Never>?
    @State private var stage: UpdateInstaller.Stage?
    @State private var failure: String?

    private enum State {
        case checking, failed, current, missing, notes(AerisRelease), available(AerisRelease)
        var title: String {
            switch self {
            case .checking: "Checking GitHub…"
            case .failed: "Couldn’t check for updates"
            case .current: "Aeris is up to date"
            case .missing, .notes: "What’s New"
            case .available: "Update available"
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                WispMark(size: 62, drawsIn: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(stage?.rawValue ?? state.title).font(.title2.bold())
                    if case .available(let release) = state {
                        Text("Aeris " + release.version.label).font(.headline).foregroundStyle(.secondary)
                    } else {
                        Text("Aeris " + updates.version.label).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if stage != nil { ProgressView().controlSize(.small) }
                else if case .checking = state { ProgressView().controlSize(.small) }
            }
            switch state {
            case .available(let release):
                notes(release, heading: "What’s New")
                Text(failure ?? (stage == .restarting
                    ? "If macOS asks, approve the new app to finish restarting. Your windows stay open until it’s ready."
                    : "Aeris will install the update and reopen your windows and tabs. Private tabs reopen with fresh sessions."))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            case .notes(let release):
                notes(release, heading: nil)
            case .current:
                Text("You have the latest version for this release channel.").foregroundStyle(.secondary)
            case .failed:
                Text("GitHub didn’t return a usable release. Check your connection and try again.")
                    .fixedSize(horizontal: false, vertical: true)
            case .missing:
                Text("There are no published notes for this version.")
            case .checking: EmptyView()
            }
            HStack {
                switch state {
                case .available(let release):
                    if stage == nil {
                        Button("Skip this version") { updates.skip(release); dismiss() }.buttonStyle(.link)
                        Spacer()
                        Button("Later") { dismiss() }.keyboardShortcut(.cancelAction)
                        Button(failure == nil ? "Update" : "Try again") { begin(release) }
                            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    } else {
                        Spacer()
                        Button("Cancel") { install?.cancel() }.disabled(stage == .restarting)
                    }
                case .failed:
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("Try again") { attempt += 1 }.keyboardShortcut(.defaultAction)
                case .checking:
                    Spacer()
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                default:
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24).frame(width: 466)
        .background(WindowBackdrop(theme: WispSage.theme))
        .interactiveDismissDisabled(stage != nil)
        .onDisappear { if stage != .restarting { install?.cancel() } }
        .task(id: attempt) { await load() }
    }

    private func begin(_ release: AerisRelease) {
        guard let window, install == nil else { return }
        failure = nil
        stage = .downloading
        install = Task {
            defer { stage = nil; install = nil }
            do { try await UpdateInstaller.install(release, from: window) { stage = $0 } }
            catch is CancellationError { return }
            catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }

    private func notes(_ release: AerisRelease, heading: String?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let heading { Text(heading).font(.headline) }
            ScrollView {
                Text(verbatim: release.notes.isEmpty ? "See the full release on GitHub." : release.notes)
                    .lineSpacing(3).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 148)
            Button { dismiss(); open(release.page) } label: {
                Label("Full release on GitHub", systemImage: "arrow.up.right")
            }.buttonStyle(.link).disabled(stage != nil)
        }.padding(16).wispSurface(cornerRadius: 14)
            // Keep long release notes on a solid reading surface in either appearance.
            .environment(\.wispLightweight, true)
    }

    private func load() async {
        switch prompt {
        case .available(let release): state = .available(release)
        case .installed(let release): state = .notes(release)
        case .check, .notes:
            state = .checking
            do {
                let releases = try await updates.fetch()
                guard !Task.isCancelled else { return }
                if case .notes = prompt {
                    state = releases.first { $0.version == updates.version }.map(State.notes) ?? .missing
                } else {
                    // Dismissing a manual offer should also postpone the automatic prompt.
                    updates.recordCheck()
                    state = AerisRelease.newest(in: releases, after: updates.version).map(State.available) ?? .current
                }
            } catch { state = .failed }
        }
    }
}
