import Foundation

/// A note attached to one site, shown whenever you're back on that site.
public struct SiteNote: Codable, Equatable, Sendable {
    public var site: String
    public var text: String
    public var modified: Date

    public init(site: String, text: String, modified: Date) {
        self.site = site
        self.text = text
        self.modified = modified
    }

    private enum CodingKeys: String, CodingKey { case site, text, modified }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        site = (try? c.decodeIfPresent(String.self, forKey: .site)) ?? ""
        text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        modified = (try? c.decodeIfPresent(Date.self, forKey: .modified)) ?? .distantPast
    }
}

/// All notes in one small JSON file: the scratchpad plus per-site notes keyed by site. Notes are personal, so
/// the file is only readable by you (0600). Decoding fills in defaults for missing keys so new fields never
/// break old files.
public struct NotesFile: Codable, Equatable, Sendable {
    public var scratchpad: String
    public var siteNotes: [String: SiteNote]
    /// Lecture mode's time-stamped notes, per video (`LecturePage.key`).
    public var lectures: [String: LectureNotes]
    /// Highlights made on pages, per page (`PageKey`).
    public var highlights: [String: PageHighlights]

    public init(scratchpad: String = "", siteNotes: [String: SiteNote] = [:], lectures: [String: LectureNotes] = [:],
                highlights: [String: PageHighlights] = [:]) {
        self.scratchpad = scratchpad
        self.siteNotes = siteNotes
        self.lectures = lectures
        self.highlights = highlights
    }

    private enum CodingKeys: String, CodingKey { case scratchpad, siteNotes, lectures, highlights }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scratchpad = (try? c.decodeIfPresent(String.self, forKey: .scratchpad)) ?? ""
        siteNotes = (try? c.decodeIfPresent([String: SiteNote].self, forKey: .siteNotes)) ?? [:]
        lectures = (try? c.decodeIfPresent([String: LectureNotes].self, forKey: .lectures)) ?? [:]
        highlights = (try? c.decodeIfPresent([String: PageHighlights].self, forKey: .highlights)) ?? [:]
    }

    /// Videos with notes, most recently changed first.
    public var lecturesWithNotes: [LectureNotes] {
        lectures.values.filter { !$0.notes.isEmpty }.sorted { a, b in
            a.modified != b.modified ? a.modified > b.modified : a.page < b.page
        }
    }

    /// Changes one video's notes, starting them if needed; a video left without notes is removed.
    public mutating func changeLecture(_ page: String, title: String, url: URL, at date: Date,
                                       _ change: (inout LectureNotes) -> Void) {
        var notes = lectures[page] ?? LectureNotes(page: page, title: title, url: url, modified: date)
        if !title.isEmpty { notes.title = title }
        change(&notes)
        lectures[page] = notes.notes.isEmpty ? nil : notes
    }

    /// Sets the note for `site`. Empty or whitespace-only text removes it.
    public mutating func setNote(_ text: String, for site: String, at date: Date) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            siteNotes[site] = nil
        } else {
            siteNotes[site] = SiteNote(site: site, text: text, modified: date)
        }
    }

    /// Sites that have a note, most recently changed first.
    public var sitesWithNotes: [SiteNote] {
        siteNotes.values.sorted { a, b in
            a.modified != b.modified ? a.modified > b.modified : a.site < b.site
        }
    }

    /// Reads the file at `url`. A missing file is empty; a damaged one throws.
    public static func load(from url: URL) throws -> NotesFile {
        guard FileManager.default.fileExists(atPath: url.path) else { return NotesFile() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(NotesFile.self, from: Data(contentsOf: url))
    }

    /// Writes the file atomically with owner-only permissions (0600), creating its folder if needed. The data
    /// goes to a 0600 temporary file first, so it's never readable by others, even for a moment.
    public func save(to url: URL) throws {
        let fileManager = FileManager.default
        let folder = url.deletingLastPathComponent()
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(self)

        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        guard fileManager.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: temporary.path])
        }
        do {
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
