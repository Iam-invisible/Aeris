import Foundation

/// Video times as people write them: "4:07", "1:02:30".
public enum VideoTimestamp {
    /// "0:05", "4:07", "12:30", "1:02:30". Fractions are dropped (a note stamped at 4:07.9 says 4:07).
    public static func text(_ seconds: Double) -> String {
        let total = seconds.isFinite ? Int(max(0, seconds).rounded(.down)) : 0
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        func pad(_ value: Int) -> String { value < 10 ? "0\(value)" : "\(value)" }
        return hours > 0 ? "\(hours):\(pad(minutes)):\(pad(secs))" : "\(minutes):\(pad(secs))"
    }

    /// Seconds for "4:07", "1:02:30", "75" or YouTube's "1h2m30s"; nil for anything else.
    public static func seconds(from text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains(":") {
            let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
            guard (2...3).contains(parts.count) else { return nil }
            var total = 0.0
            for (index, part) in parts.enumerated() {
                guard let value = Double(part), value >= 0, part.allSatisfy({ $0.isNumber || $0 == "." }) else { return nil }
                if index > 0, value >= 60 { return nil }
                total = total * 60 + value
            }
            return total
        }
        if let value = Double(trimmed), value >= 0 { return value }
        // "1h2m30s", "90s", "2m"
        var total = 0.0, number = "", sawUnit = false
        for character in trimmed {
            if character.isNumber {
                number.append(character)
            } else if let unit = ["h": 3600.0, "m": 60, "s": 1][String(character)], let value = Double(number) {
                total += value * unit
                number = ""
                sawUnit = true
            } else {
                return nil
            }
        }
        guard number.isEmpty, sawUnit else { return nil }
        return total
    }
}

/// Where a video page's notes are kept: one key per video, so the same lecture opened from a playlist, a
/// share link or with a start time ("&t=90") finds the same notes.
public enum LecturePage {
    /// "youtube.com/watch?v=ID" for YouTube in any of its link shapes; otherwise the host (without "www.") and
    /// path, without the query or fragment. Nil for pages that aren't http(s).
    public static func key(for url: URL) -> String? {
        guard let host = LoginSite.host(of: url) else { return nil }
        if let id = youTubeVideoID(url) { return "youtube.com/watch?v=\(id)" }
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        var path = url.path(percentEncoded: true)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return site + (path == "/" ? "" : path)
    }

    /// The video's ID for youtube.com/watch?v=, youtu.be/, /shorts/, /embed/, /live/ and m./music. hosts.
    public static func youTubeVideoID(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        var id: String?
        if host == "youtu.be" {
            id = parts.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtube-nocookie.com"
                    || host.hasSuffix(".youtube-nocookie.com") {
            if parts.first == "watch" {
                id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
            } else if let first = parts.first, ["shorts", "embed", "live", "v"].contains(first), parts.count > 1 {
                id = parts[1]
            }
        }
        guard let id, (6...20).contains(id.count),
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        return id
    }

    public static func isYouTube(_ url: URL) -> Bool { youTubeVideoID(url) != nil }

    /// The link to `seconds` into the video, for notes copied elsewhere ("…watch?v=ID&t=247s").
    public static func link(_ url: URL, at seconds: Double) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let t = "\(Int(max(0, seconds)))"
        if youTubeVideoID(url) != nil {
            var items = (components.queryItems ?? []).filter { $0.name != "t" }
            items.append(URLQueryItem(name: "t", value: t + "s"))
            components.queryItems = items
        } else {
            components.fragment = "t=" + t
        }
        return components.url ?? url
    }
}

/// One note stamped with the video's time when you started writing it.
public struct LectureNote: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// Seconds into the video.
    public var seconds: Double
    public var text: String
    public var created: Date

    public init(id: UUID = UUID(), seconds: Double, text: String, created: Date) {
        self.id = id
        self.seconds = seconds
        self.text = text
        self.created = created
    }

    public var stamp: String { VideoTimestamp.text(seconds) }
}

/// A video's notes, in time order.
public struct LectureNotes: Codable, Equatable, Identifiable, Sendable {
    /// `LecturePage.key(for:)`.
    public var page: String
    public var title: String
    public var url: URL
    public var notes: [LectureNote]
    public var modified: Date

    public var id: String { page }

    public init(page: String, title: String, url: URL, notes: [LectureNote] = [], modified: Date) {
        self.page = page
        self.title = title
        self.url = url
        self.notes = notes
        self.modified = modified
    }

    /// Adds a note in time order (empty text is ignored).
    public mutating func add(_ text: String, at seconds: Double, on date: Date) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let note = LectureNote(seconds: max(0, seconds.isFinite ? seconds : 0), text: text, created: date)
        let index = notes.firstIndex { $0.seconds > note.seconds } ?? notes.count
        notes.insert(note, at: index)
        modified = date
    }

    public mutating func edit(_ id: UUID, text: String, on date: Date) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return remove(id, on: date) }
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[index].text = text
        modified = date
    }

    public mutating func remove(_ id: UUID, on date: Date) {
        notes.removeAll { $0.id == id }
        modified = date
    }

    /// The notes as Markdown, each stamp a link to that moment: "- [4:07](…&t=247s) Krebs cycle".
    public var markdown: String {
        var lines = ["## " + (title.isEmpty ? url.absoluteString : title), ""]
        for note in notes {
            lines.append("- [\(note.stamp)](\(LecturePage.link(url, at: note.seconds).absoluteString)) \(note.text)")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// The playback speed you last picked on each site, so lectures there start at it.
public enum PlaybackSpeed {
    /// The speeds offered in the lecture panel.
    public static let choices: [Double] = [0.75, 1, 1.25, 1.5, 1.75, 2]
    public static let range: ClosedRange<Double> = 0.25...4

    /// The key a site's speed is kept under: the host without "www.".
    public static func site(for url: URL) -> String? {
        guard let host = LoginSite.host(of: url) else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// A speed within `range`, rounded to hundredths (sites report 1.2500000001).
    public static func clamped(_ rate: Double) -> Double? {
        guard rate.isFinite, rate > 0 else { return nil }
        return (min(max(rate, range.lowerBound), range.upperBound) * 100).rounded() / 100
    }

    /// The remembered speeds after picking `rate` on `site`: 1× is the default, so it's forgotten rather than kept.
    public static func remember(_ rate: Double, for site: String, in speeds: [String: Double]) -> [String: Double] {
        var speeds = speeds
        guard let rate = clamped(rate) else { return speeds }
        speeds[site] = rate == 1 ? nil : rate
        return speeds
    }

    /// "1.5×", "2×", "0.75×".
    public static func label(_ rate: Double) -> String {
        let text = rate == rate.rounded() ? String(Int(rate)) : String(format: "%g", (rate * 100).rounded() / 100)
        return text + "×"
    }
}
