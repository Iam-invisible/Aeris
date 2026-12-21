import Foundation

/// The rules around a tab's short name: which titles are worth shortening, and cleaning up what the model
/// suggests. A name the user typed always wins over an automatic one.
public enum TabNaming {
    /// Longest name kept, in characters.
    public static let maxLength = 40

    /// Titles longer than this, or with a site name tacked on ("Article - Site"), get a short name
    /// automatically.
    public static let longTitle = 32

    private static let separators = [" - ", " – ", " — ", " | ", " · ", " • ", " :: "]

    /// True for a title an automatic name would actually improve.
    public static func needsShortName(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 12 else { return false }
        return trimmed.count > longTitle || separators.contains { trimmed.contains($0) }
    }

    /// The suggestion as one clean line: no quotes, no trailing punctuation, at most `maxLength` characters
    /// (cut at a word). Nil when nothing's left, or when it isn't shorter than the original title.
    public static func sanitized(_ suggestion: String, original: String) -> String? {
        let firstLine = suggestion.split(whereSeparator: \.isNewline)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map(String.init) ?? ""
        let quotes: Set<Character> = ["\"", "“", "”", "'", "‘", "’", "`", "«", "»"]
        var name = String(firstLine.filter { !quotes.contains($0) && !$0.isNewline })
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if name.lowercased().hasPrefix("name:") {
            name = String(name.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        }
        while let last = name.last, ".:;,-–—|".contains(last) { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespaces)
        // Judge the model's answer before cutting it: a repeated title isn't a short name.
        let originalTrimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count < originalTrimmed.count,
              name.compare(originalTrimmed, options: .caseInsensitive) != .orderedSame else { return nil }
        // "HTTP - Wiki" is the title cut short, not a name.
        guard !separators.contains(where: { name.contains($0) }) else { return nil }
        if name.count > maxLength {
            let cut = name.prefix(maxLength)
            name = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)
        }
        return casedLikeTitle(name, original: originalTrimmed)
    }

    /// The model often lowercases words it copies ("web browser" from "Web browser - Wikipedia"). When the
    /// name appears in the title, use the title's own capitalization.
    static func casedLikeTitle(_ name: String, original: String) -> String {
        guard let range = original.range(of: name, options: [.caseInsensitive, .diacriticInsensitive]),
              original[range].count == name.count else { return name }
        return String(original[range])
    }

    /// The title without the site's name ("HTTP" for "HTTP - Wikipedia" on en.wikipedia.org), used when the
    /// model's answer isn't usable. Nil when no end of the title names the site.
    public static func withoutSiteName(_ title: String, host: String?) -> String? {
        guard let host = host?.lowercased(), !host.isEmpty else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let separator = separators
            .compactMap({ sep in trimmed.range(of: sep, options: .backwards).map { (sep, $0) } })
            .max(by: { $0.1.lowerBound < $1.1.lowerBound }) else { return nil }
        let parts = trimmed.components(separatedBy: separator.0).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2 else { return nil }
        func namesSite(_ part: String) -> Bool {
            let compact = part.lowercased().filter { $0.isLetter || $0.isNumber }
            guard compact.count >= 3 else { return false }
            let labels = host.split(separator: ".").map { String($0) }
            return host.filter { $0.isLetter || $0.isNumber }.contains(compact)
                || labels.contains { $0.count >= 3 && compact.contains($0) && !["www", "com", "org", "net"].contains($0) }
        }
        let rest: [String]
        if namesSite(parts[parts.count - 1]) { rest = Array(parts.dropLast()) }
        else if namesSite(parts[0]) { rest = Array(parts.dropFirst()) }
        else { return nil }
        let name = rest.joined(separator: separator.0).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= maxLength else { return nil }
        return name
    }

    /// A name typed by the user: trimmed and kept to one line. Nil for an empty name (use the page's title).
    public static func typed(_ text: String) -> String? {
        let name = text.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : String(name.prefix(200))
    }
}
