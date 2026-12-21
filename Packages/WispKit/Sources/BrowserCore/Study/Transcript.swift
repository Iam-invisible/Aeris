import Foundation

/// One line of a video's transcript, from its start time.
public struct TranscriptLine: Equatable, Sendable, Identifiable {
    public var start: Double
    public var text: String
    public var id: Double { start }

    public init(start: Double, text: String) {
        self.start = start
        self.text = text
    }
}

/// Turns what a site exposes (caption cues, YouTube's caption file, its transcript panel) into readable lines.
public enum Transcript {
    /// Cues closer together than this, without a sentence ending between them, are joined into one line.
    static let joinWithin: Double = 6
    static let maxLineLength = 220

    /// Cleans raw cues: tags and speaker markup stripped, entities decoded, empty and repeated cues dropped
    /// (YouTube's rolling captions repeat each line), then short cues joined into sentence-sized lines.
    public static func lines(fromCues cues: [(start: Double, text: String)]) -> [TranscriptLine] {
        var cleaned: [TranscriptLine] = []
        for cue in cues.sorted(by: { $0.start < $1.start }) {
            let text = cleanCue(cue.text)
            guard cue.start.isFinite, !text.isEmpty else { continue }
            if let last = cleaned.last, last.text == text || last.text.hasSuffix(text) { continue }
            cleaned.append(TranscriptLine(start: max(0, cue.start), text: text))
        }
        var joined: [TranscriptLine] = []
        for line in cleaned {
            if var last = joined.last, line.start - last.start < joinWithin,
               !last.text.hasSuffix("."), !last.text.hasSuffix("?"), !last.text.hasSuffix("!"),
               last.text.count + line.text.count < maxLineLength {
                last.text += " " + line.text
                joined[joined.count - 1] = last
            } else {
                joined.append(line)
            }
        }
        return joined
    }

    /// YouTube's caption file in its "json3" form: `{"events":[{"tStartMs":0,"segs":[{"utf8":"Hello"}]}]}`.
    public static func lines(fromYouTubeJSON data: Data) -> [TranscriptLine] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = root["events"] as? [[String: Any]] else { return [] }
        let cues = events.compactMap { event -> (start: Double, text: String)? in
            guard let start = (event["tStartMs"] as? NSNumber)?.doubleValue, let segments = event["segs"] as? [[String: Any]] else { return nil }
            let text = segments.compactMap { $0["utf8"] as? String }.joined()
            return (start / 1000, text)
        }
        return lines(fromCues: cues)
    }

    /// YouTube's older XML caption file: `<transcript><text start="1.2" dur="3">Hello</text></transcript>`.
    public static func lines(fromTimedTextXML xml: String) -> [TranscriptLine] {
        guard let regex = try? NSRegularExpression(pattern: "<text[^>]*\\bstart=\"([0-9.]+)\"[^>]*>(.*?)</text>",
                                                   options: [.dotMatchesLineSeparators]) else { return [] }
        let range = NSRange(xml.startIndex..., in: xml)
        let cues = regex.matches(in: xml, range: range).compactMap { match -> (start: Double, text: String)? in
            guard let startRange = Range(match.range(at: 1), in: xml), let textRange = Range(match.range(at: 2), in: xml),
                  let start = Double(xml[startRange]) else { return nil }
            // The text inside is escaped once more ("&amp;#39;").
            return (start, String(xml[textRange]).replacingOccurrences(of: "&amp;", with: "&"))
        }
        return lines(fromCues: cues)
    }

    /// Lines read from a transcript panel: each a time label ("4:07") and its text.
    public static func lines(fromLabeled rows: [(time: String, text: String)]) -> [TranscriptLine] {
        lines(fromCues: rows.compactMap { row in VideoTimestamp.seconds(from: row.time).map { ($0, row.text) } })
    }

    /// The line playing at `seconds`: the last one that started at or before it.
    public static func index(at seconds: Double, in lines: [TranscriptLine]) -> Int? {
        guard let first = lines.first, seconds >= first.start else { return nil }
        var low = 0, high = lines.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lines[mid].start <= seconds { low = mid } else { high = mid - 1 }
        }
        return low
    }

    /// Lines containing every word of `query` (case- and accent-insensitive).
    public static func search(_ query: String, in lines: [TranscriptLine]) -> [TranscriptLine] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return lines }
        return lines.filter { line in
            words.allSatisfy { line.text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    static func cleanCue(_ text: String) -> String {
        var text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = HTMLText.plainText(from: text.replacingOccurrences(of: "<", with: "&lt;"))
        // Sound labels ("[Music]", "(applause)") aren't words anyone wants to read or search.
        text = text.replacingOccurrences(of: "\\[[^\\]]{1,30}\\]|♪+", with: " ", options: .regularExpression)
        return text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "-– ").union(.whitespaces))
    }
}
