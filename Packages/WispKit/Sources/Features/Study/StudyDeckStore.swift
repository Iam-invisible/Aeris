import BrowserCore
import Foundation
import Observation

/// Every Space's flashcards, read from `study-decks.json` the first time a deck is needed (saving cards or
/// reviewing them). Changes save a moment later (and on quit), atomically and off the main thread.
@MainActor
@Observable
public final class StudyDeckStore {
    public private(set) var file = StudyDecksFile()
    public private(set) var problem: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let writes = DispatchQueue(label: "wisp.study.decks", qos: .utility)
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var canSave = true

    public init(fileURL: URL) {
        self.fileURL = fileURL
        do {
            file = try StudyDecksFile.load(from: fileURL)
        } catch {
            problem = "\(Brand.name) couldn't read your flashcards."
            canSave = false
        }
    }

    /// Whether the file exists, without reading it (to show a due count at launch only for people with cards).
    public nonisolated static func exists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public func counts(in space: UUID, at date: Date = .now) -> DeckCounts { file.counts(in: space, at: date) }

    public func due(in space: UUID, at date: Date = .now) -> [Flashcard] { file.due(in: space, at: date) }

    public func cards(in space: UUID) -> [Flashcard] { file.cards(in: space) }

    public func contains(front: String, in space: UUID) -> Bool { file.contains(front: front, in: space) }

    @discardableResult
    public func add(_ cards: [Flashcard], to space: UUID) -> Int {
        let added = file.add(cards, to: space)
        if added > 0 { scheduleSave() }
        return added
    }

    public func review(_ id: UUID, grade: ReviewGrade, in space: UUID) {
        file.review(id, grade: grade, in: space, at: .now)
        scheduleSave()
    }

    public func remove(_ id: UUID, from space: UUID) {
        file.remove(id, from: space)
        scheduleSave()
    }

    public func removeAll(in space: UUID) {
        file.removeAll(in: space)
        scheduleSave()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func saveNow() {
        pendingSave = nil
        guard canSave else { return }
        let file = file
        let url = fileURL
        writes.async { [weak self] in
            do {
                try file.save(to: url)
            } catch {
                Task { @MainActor in self?.problem = "\(Brand.name) couldn't save your flashcards." }
            }
        }
    }

    /// Writes anything still waiting and blocks until it's on disk (quitting).
    public func flush() {
        if pendingSave != nil {
            pendingSave?.cancel()
            saveNow()
        }
        writes.sync {}
    }
}
