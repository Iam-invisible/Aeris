import AppKit
import BrowserCore
import WebEngine

enum UpdateFailure: LocalizedError, Equatable {
    case busy, location, download, archive, signature, version, system, handoff, unsupportedPage, rollback

    var errorDescription: String? {
        switch self {
        case .busy: "Finish your downloads and mod changes before restarting."
        case .location: "Move Aeris to a writable Applications folder and try again."
        case .download: "The download was interrupted. Check your connection and try again."
        case .archive: "The update package is incomplete or doesn’t match the release."
        case .signature: "Aeris couldn’t verify the developer’s signature."
        case .version: "This package doesn’t contain the expected new version of Aeris."
        case .system: "This update needs a newer version of macOS."
        case .handoff: "Aeris couldn’t transfer your tabs. Your current windows are still open."
        case .unsupportedPage: "A temporary page can’t be reopened. Save your work and close that tab first."
        case .rollback: "Aeris couldn’t restore the old app on disk. Save your work before quitting."
        }
    }
}

/// Installs only after an explicit click. Keep the existing browser alive until the signed
/// replacement has read and accepted every window, or exchange the bundles back on failure.
@MainActor
enum UpdateInstaller {
    enum Stage: String {
        case downloading = "Downloading update…"
        case verifying = "Verifying update…"
        case restarting = "Restarting Aeris…"
    }

    static func install(_ release: AerisRelease, from window: StockWindow,
                        progress: (Stage) -> Void) async throws {
        let app = window.app
        guard !app.installingUpdate else { throw UpdateFailure.busy }
        app.installingUpdate = true
        defer { app.installingUpdate = false }
        func ready() throws {
            guard DownloadManager.shared.activeItems.isEmpty, app.shelf.busy.isEmpty else { throw UpdateFailure.busy }
            guard app.windows.contains(where: { $0 === window }) else { throw CancellationError() }
        }
        try ready()
        let installed = Bundle.main.bundleURL
        let package = try UpdatePackage(for: installed)
        var cleanup = true
        defer { if cleanup { package.discard() } }
        progress(.downloading)
        let archive = try await package.download(release)
        try Task.checkCancellation()
        progress(.verifying)
        try await Task.detached(priority: .userInitiated) {
            try package.prepare(archive, release: release, installed: installed)
        }.value
        try Task.checkCancellation()
        try ready()
        for page in app.windows.flatMap({ $0.tabs.compactMap(\.webView) }) {
            if await FormEdits.mayLoseInput(in: page) {
                let alert = NSAlert()
                alert.messageText = "Some pages may have unsaved changes"
                alert.informativeText = "Your tabs will reopen, but unsaved edits could be lost. Save your work before restarting."
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Restart anyway")
                guard alert.runModal() == .alertSecondButtonReturn else { throw CancellationError() }
                break
            }
        }
        try Task.checkCancellation()
        try ready()
        progress(.restarting)
        do {
            try await replace(installed, with: package.candidate, version: release.version) {
                try ready()
                return try UpdateSession(app: app, frontWindow: window)
            }
        } catch UpdateFailure.rollback {
            cleanup = false
            throw UpdateFailure.rollback
        }
        package.discard()
        cleanup = false
        NSApp.terminate(nil)
    }

    static func replace(_ installed: URL, with candidate: URL, version: AerisVersion,
                        snapshot: () throws -> UpdateSession) async throws {
        // A form warning can stay open indefinitely. Recheck both bundles before exchanging them.
        try UpdateSignature.verify(candidate, installed: installed, expected: version)
        let channel = try UpdateChannel()
        defer { channel.finish() }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        config.activates = false
        config.environment = [UpdateChannel.key: channel.token]
        func swap() -> Bool { renamex_np(installed.path, candidate.path, UInt32(RENAME_SWAP)) == 0 }
        guard swap() else { throw UpdateFailure.location }
        do {
            let launched = try await NSWorkspace.shared.openApplication(at: installed, configuration: config)
            let pid = launched.processIdentifier
            guard pid != getpid(), pid > 1, !launched.isTerminated else { throw UpdateFailure.handoff }
            try await Task.detached { try channel.waitForLaunch(pid) }.value
            // Include tabs opened while the download or a system approval was pending.
            let session = try snapshot()
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .binary
            let data = try encoder.encode(session)
            guard data.count <= UpdateChannel.limit else { throw UpdateFailure.handoff }
            try await Task.detached { try channel.deliver(data, to: pid) }.value
        } catch {
            guard swap() else { throw UpdateFailure.rollback }
            throw error
        }
    }
}
