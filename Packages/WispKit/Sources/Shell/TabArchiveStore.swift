import BrowserCore
import Foundation
import Observation

/// Archived Tabs for the whole app: tabs auto-archive closed, kept for 30 days so they can be reopened.
/// The file is read the first time the list is needed and saved a moment after each change.
@MainActor
@Observable
final class TabArchiveStore {
    private(set) var archive: TabArchive
    @ObservationIgnored private let file: TabArchiveFile
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(file: TabArchiveFile) {
        self.file = file
        var loaded = file.load()
        loaded.prune(now: .now)
        archive = loaded
    }

    func add(_ tabs: [ArchivedTab]) {
        guard !tabs.isEmpty else { return }
        archive.add(tabs)
        scheduleSave()
    }

    func remove(_ id: UUID) {
        archive.remove(id)
        scheduleSave()
    }

    func removeAll() {
        archive.removeAll()
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            try? self.file.save(self.archive)
        }
    }

    func saveNow() {
        saveTask?.cancel()
        try? file.save(archive)
    }
}
