import BrowserCore
import Foundation
import Observation

/// The scratchpad and per-site notes, read from `notes.json` when the notes panel first opens. Typing saves
/// a moment after the last keystroke (and on quit), atomically and off the main thread. The file is plain
/// text with owner-only permissions, like the rest of Wisp's data.
@MainActor
@Observable
public final class NotesStore {
    public private(set) var file = NotesFile()
    public private(set) var problem: String?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let writes = DispatchQueue(label: "wisp.notes.file", qos: .utility)
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    @ObservationIgnored private var canSave = true

    public init(fileURL: URL) {
        self.fileURL = fileURL
        do {
            file = try NotesFile.load(from: fileURL)
        } catch {
            problem = "\(Brand.name) couldn't read your notes."
            canSave = false
        }
    }

    public var scratchpad: String {
        get { file.scratchpad }
        set {
            file.scratchpad = newValue
            scheduleSave()
        }
    }

    public func note(for site: String) -> String { file.siteNotes[site]?.text ?? "" }

    public func setNote(_ text: String, for site: String) {
        file.setNote(text, for: site, at: Date())
        scheduleSave()
    }

    /// Adds quoted text to a site's note (or the scratchpad when there's no site).
    public func append(_ text: String, toSite site: String?) {
        if let site {
            setNote(NoteSite.appending(text, to: note(for: site)), for: site)
        } else {
            scratchpad = NoteSite.appending(text, to: scratchpad)
        }
    }

    // MARK: Lecture notes

    /// A video's time-stamped notes (`LecturePage.key`), or nil before the first one.
    public func lecture(_ page: String) -> LectureNotes? { file.lectures[page] }

    public var lectures: [LectureNotes] { file.lecturesWithNotes }

    /// Changes a video's notes and saves them.
    public func changeLecture(_ page: String, title: String, url: URL, _ change: (inout LectureNotes) -> Void) {
        file.changeLecture(page, title: title, url: url, at: Date(), change)
        scheduleSave()
    }

    // MARK: Highlights

    /// Pages with highlights, most recently changed first (Notes ▸ Highlights).
    public var highlightPages: [PageHighlights] { file.pagesWithHighlights }

    /// A page's highlights (`PageKey`), to draw them again.
    public func highlights(for page: String) -> [Highlight] { file.highlights[page]?.highlights ?? [] }

    public func addHighlight(_ highlight: Highlight, page: String, url: URL, title: String) {
        file.addHighlight(highlight, page: page, url: url, title: title, at: Date())
        scheduleSave()
    }

    public func removeHighlight(_ id: UUID, page: String) {
        file.removeHighlight(id, page: page, at: Date())
        scheduleSave()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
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
                Task { @MainActor in self?.problem = "\(Brand.name) couldn't save your notes." }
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
