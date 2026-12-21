import BrowserCore
import Foundation
import Observation

/// What the assistant remembers about the person across chats ("Memory about you" in Settings ▸ Tools),
/// kept in `assistant-memory.json` on this Mac only. Nothing is read until memory is used or its list is
/// shown, and each change is written right away (atomically, readable only by this user).
@MainActor
@Observable
public final class AssistantMemoryStore {
    /// The one store, opened the first time it's touched.
    public static let shared = AssistantMemoryStore(fileURL: defaultFileURL)

    nonisolated static var defaultFileURL: URL {
        Brand.applicationSupportURL.appendingPathComponent("assistant-memory.json")
    }

    /// Whether anything is remembered, without reading the file (it's deleted when the last fact goes).
    public nonisolated static var hasSavedMemory: Bool {
        FileManager.default.fileExists(atPath: defaultFileURL.path)
    }

    public private(set) var memory = AssistantMemory()
    /// Why the file couldn't be read or written, for Settings.
    public private(set) var problem: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let writes = DispatchQueue(label: "wisp.assistant-memory.file", qos: .utility)

    public init(fileURL: URL) {
        self.fileURL = fileURL
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            memory = try JSONDecoder().decode(AssistantMemory.self, from: Data(contentsOf: fileURL))
        } catch {
            // Leave the unreadable file alone: saving is blocked so it isn't overwritten.
            problem = "\(Brand.name) couldn't read what the assistant remembers."
        }
    }

    public var facts: [MemoryFact] { memory.facts }

    /// What the model reads about the user, or nil when nothing is remembered.
    public var promptBlock: String? { memory.promptBlock() }

    @discardableResult
    public func add(_ text: String, source: MemoryFact.Source) -> MemoryFact? {
        guard let fact = memory.add(text, source: source) else { return nil }
        persist()
        return fact
    }

    public func remove(_ id: UUID) {
        memory.remove(id)
        persist()
    }

    @discardableResult
    public func forget(matching words: String) -> [MemoryFact] {
        let gone = memory.forget(matching: words)
        if !gone.isEmpty { persist() }
        return gone
    }

    public func removeAll() {
        memory.removeAll()
        persist()
    }

    private func persist() {
        guard problem == nil else { return }
        let memory = memory
        let url = fileURL
        writes.async { [weak self] in
            do {
                // Nothing left: no file at all, rather than an empty one.
                guard !memory.facts.isEmpty else {
                    if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                    return
                }
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(memory).write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            } catch {
                Task { @MainActor in self?.problem = "\(Brand.name) couldn't save what the assistant remembers." }
            }
        }
    }

    /// Blocks until every change so far is on disk (quitting, tests).
    public func flush() { writes.sync {} }
}
