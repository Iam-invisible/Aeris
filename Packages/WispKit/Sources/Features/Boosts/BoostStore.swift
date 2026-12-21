import BrowserCore
import Foundation
import Observation

/// Every boost, read from `boosts.json` the first time they're needed and written back after each change
/// (atomically, off the main thread, in order). `onChange` tells Shell to reinstall the page script.
@MainActor
@Observable
public final class BoostStore {
    public private(set) var boosts: [Boost] = []
    /// Why the file couldn't be read or written, for the boost panel.
    public private(set) var problem: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let writes = DispatchQueue(label: "wisp.boosts.file", qos: .utility)
    /// Called after every change, with the new list.
    @ObservationIgnored public var onChange: ([Boost]) -> Void = { _ in }

    public init(fileURL: URL) {
        self.fileURL = fileURL
        do {
            boosts = try BoostsFile.load(from: fileURL).boosts
        } catch {
            // Keep the unreadable file as it is; saving is blocked so it isn't overwritten.
            problem = "\(Brand.name) couldn't read your boosts."
        }
    }

    /// The boost for a page's site (the most specific one), enabled or not.
    public func boost(for url: URL?) -> Boost? {
        guard let url, let key = BoostMatching.siteKey(for: url) else { return nil }
        return boosts.filter { key == $0.site || key.hasSuffix("." + $0.site) }.max { $0.site.count < $1.site.count }
    }

    /// Adds or replaces a boost (by id). A boost with nothing left in it is removed.
    public func save(_ boost: Boost) {
        var boost = boost
        boost.modified = Date()
        if let index = boosts.firstIndex(where: { $0.id == boost.id }) {
            if boost.isEmpty { boosts.remove(at: index) } else { boosts[index] = boost }
        } else if !boost.isEmpty {
            boosts.append(boost)
        }
        persist()
    }

    public func delete(_ id: UUID) {
        boosts.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        onChange(boosts)
        guard problem == nil else { return }
        let file = BoostsFile(boosts: boosts)
        let url = fileURL
        writes.async { [weak self] in
            do {
                try file.save(to: url)
            } catch {
                Task { @MainActor in self?.problem = "\(Brand.name) couldn't save your boosts." }
            }
        }
    }

    /// Blocks until every change so far is on disk (quitting, tests).
    public func flush() { writes.sync {} }
}
