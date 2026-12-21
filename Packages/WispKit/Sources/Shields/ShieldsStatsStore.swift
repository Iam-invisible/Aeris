import BrowserCore
import Foundation
import Observation

/// Keeps `ShieldsStats` on disk. Blocked requests arrive many per page, so saving is debounced; nothing is
/// loaded until the first block or the first look at Settings.
@MainActor
@Observable
public final class ShieldsStatsStore {
    @ObservationIgnored private let url: URL
    @ObservationIgnored private var loaded: ShieldsStats?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    public init(url: URL = Brand.applicationSupportURL.appendingPathComponent("shields-stats.json")) {
        self.url = url
    }

    /// Observable: Settings updates live while it's open.
    public var stats: ShieldsStats {
        get {
            access(keyPath: \.stats)
            return current
        }
        set {
            withMutation(keyPath: \.stats) { loaded = newValue }
            scheduleSave()
        }
    }

    private var current: ShieldsStats {
        if let loaded { return loaded }
        let decoded = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(ShieldsStats.self, from: $0) }
        let stats = decoded ?? ShieldsStats()
        loaded = stats
        return stats
    }

    public func record(_ blockedURL: URL) {
        _ = current // load from disk first
        withMutation(keyPath: \.stats) { loaded?.record(blockedURL) } // in place: no copy per request
        scheduleSave()
    }

    public func reset() {
        stats = ShieldsStats()
    }

    private func scheduleSave() {
        guard saveTask == nil else { return }
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(10))
            self?.saveNow()
        }
    }

    /// Writes pending changes (also called when the app quits).
    public func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard let loaded, let data = try? JSONEncoder().encode(loaded) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
