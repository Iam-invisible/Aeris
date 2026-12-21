import Foundation

/// Keeps sleeping tabs' snapshots (the small JPEG shown while a tab wakes) on disk instead of in Wisp's memory.
///
/// Why: a snapshot is 50–200 KB, and it's only looked at for the second or so a tab takes to wake (or in the tab
/// overview). With many tabs asleep they added up to ~10 MB of the app's own memory for pictures nobody was
/// looking at. On disk they cost nothing until read back. Private windows don't use this: their snapshots stay
/// in memory, so nothing from them is written down.
///
/// All file work happens on one serial queue, in the order it was asked for, so a read sees the write before it
/// and a removal can't be overtaken by the write it follows. Files live in Caches (macOS may clear it; a missing
/// snapshot just means the tab wakes without the cover) and are cleared at launch.
public final class SleepSnapshotStore: Sendable {
    public static let shared = SleepSnapshotStore(directory: FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: Bundle.main.bundleIdentifier ?? "com.wisp.browser", directoryHint: .isDirectory)
        .appending(path: "Sleep snapshots", directoryHint: .isDirectory))

    public let directory: URL
    private let queue = DispatchQueue(label: "wisp.sleep-snapshots", qos: .utility)

    public init(directory: URL) {
        self.directory = directory
    }

    func file(for id: UUID) -> URL {
        directory.appending(path: "\(id.uuidString).jpg", directoryHint: .notDirectory)
    }

    /// Saves `data` as tab `id`'s snapshot, in the background.
    public func save(_ data: Data, for id: UUID) {
        let file = file(for: id), directory = directory
        queue.async {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
            try? data.write(to: file, options: [.atomic])
        }
    }

    /// Tab `id`'s snapshot, once any save still queued for it has finished. Nil if there's none.
    public func read(for id: UUID) -> Data? {
        let file = file(for: id)
        return queue.sync { try? Data(contentsOf: file) }
    }

    /// Preserve save order without blocking the main thread on queued disk writes.
    public func readAsync(for id: UUID) async -> Data? {
        let file = file(for: id)
        return await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: try? Data(contentsOf: file)) }
        }
    }

    /// Forgets tab `id`'s snapshot (it woke up), in the background.
    public func remove(for id: UUID) {
        let file = file(for: id)
        queue.async { try? FileManager.default.removeItem(at: file) }
    }

    /// Deletes the snapshots of tabs that aren't asleep any more (closed while asleep, say). In the background.
    public func prune(keeping ids: Set<UUID>) {
        let directory = directory
        queue.async {
            guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            else { return }
            for file in files {
                let name = file.deletingPathExtension().lastPathComponent
                if let id = UUID(uuidString: name), ids.contains(id) { continue }
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Deletes every snapshot (at launch: no tab is asleep with a snapshot yet).
    public func removeAll() {
        prune(keeping: [])
    }

    /// Waits for queued saves and removals. For tests.
    public func flush() {
        queue.sync {}
    }
}
