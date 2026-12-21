import Foundation

/// Spots downloads with meaningless names ("IMG_1234.jpg", "a3f9c2e1.pdf") so the assistant can offer a
/// better one, and cleans the model's suggestion into a safe file name that keeps the original extension.
public enum DownloadNaming {
    static let maxLength = 80

    private static let genericPattern =
        #"^(downloads?|files?|documents?|untitled|attachments?|exports?|images?|img|scans?)[ _-]*\d*[ _-]*(\(\d+\))?$"#
    private static let cameraPattern =
        #"^(img|dsc|dscn|dscf|pxl|mvimg|vid|mov|photo|screenshot)[ _-]?\d{3,}([ _-]\d+)*[ _-]*(\(\d+\))?$"#

    /// True for names that say nothing about the file: a UUID; hex of 8+ chars; mostly digits (6+ digits); generic words ("download", "file", "document", "untitled", "attachment", "export", "image", "img", "scan") optionally followed by digits, "_", "-", or " (1)"; IMG_1234-style camera names. Judge the stem (without extension). "Quarterly report 2026.pdf" → false.
    public static func looksMachineMade(_ filename: String) -> Bool {
        let (stem, _) = split(filename.trimmingCharacters(in: .whitespacesAndNewlines))
        let name = stem.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return true }

        if UUID(uuidString: name) != nil { return true }

        // Hex, allowing "-" and "_" between groups; a digit is required so ordinary words ("defaced") pass.
        let compact = name.filter { $0 != "-" && $0 != "_" }
        if compact.count >= 8, compact.allSatisfy(\.isHexDigit), compact.contains(where: \.isNumber) { return true }

        let digits = name.filter { $0.isASCII && $0.isNumber }.count
        let alphanumerics = name.filter { $0.isLetter || $0.isNumber }.count
        if digits >= 6, digits * 2 > alphanumerics { return true }

        return matches(genericPattern, name) || matches(cameraPattern, name)
    }

    /// Cleans a model's suggestion: strips quotes, path separators ("/", ":"), control characters, leading dots, trailing dots/spaces; collapses whitespace; max 80 characters (cut at a word boundary); keeps the ORIGINAL file's extension (replacing any extension the suggestion added). nil if the result is empty or equals the original filename (case-insensitive).
    ///
    /// Only the first non-empty line of the suggestion is used, and the 80-character limit applies to the name
    /// without its extension.
    public static func sanitized(_ suggestion: String, original: String) -> String? {
        let firstLine = suggestion.split(whereSeparator: \.isNewline)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map(String.init) ?? ""
        let quotes: Set<Character> = ["\"", "“", "”", "„", "«", "»", "`"]
        let edgeQuotes = CharacterSet(charactersIn: "'‘’")
        var name = String(firstLine.compactMap { character -> Character? in
            if quotes.contains(character) { return nil }
            if character == "/" || character == ":" || character == "\\" { return " " }
            if character.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) { return " " }
            return character
        })
        name = collapse(name).trimmingCharacters(in: edgeQuotes.union(.whitespaces))

        let originalExtension = split(original).extension
        let (suggestedStem, suggestedExtension) = split(name)
        if let suggestedExtension, looksLikeExtension(suggestedExtension, original: originalExtension) {
            name = suggestedStem
        }

        name = trimEdges(name)
        if name.count > maxLength {
            let window = name.prefix(maxLength)
            if let space = window.lastIndex(of: " "), space > window.startIndex {
                name = String(window[..<space])
            } else {
                name = String(window)
            }
            name = trimEdges(name)
        }
        guard !name.isEmpty, !isPlaceholder(name) else { return nil }

        let result = originalExtension.map { "\(name).\($0)" } ?? name
        return result.lowercased() == original.lowercased() ? nil : result
    }

    /// Whether there's anything to name a file after: the title of the page it came from (not just a web
    /// address or the file's own name). Without one the model can only guess, and tends to echo its
    /// instructions ("Short description of the text"), so the file keeps its name.
    public static func hasContext(filename: String, pageTitle: String?) -> Bool {
        guard let title = pageTitle?.trimmingCharacters(in: .whitespacesAndNewlines), title.count >= 3 else { return false }
        let lowered = title.lowercased()
        if lowered == filename.lowercased() || lowered == split(filename).stem.lowercased() { return false }
        if lowered.hasPrefix("http://") || lowered.hasPrefix("https://") { return false }
        // A bare host or address ("127.0.0.1", "example.com") says nothing about the file.
        return title.contains(" ") || !title.contains(".")
    }

    /// Answers that describe a name instead of being one ("Short description of the text", "New file name"),
    /// or say nothing ("Download", "File 2").
    static func isPlaceholder(_ name: String) -> Bool {
        let lowered = name.lowercased()
        let echoes = ["description", "descriptive", "file name", "filename", "new name", "short name",
                      "sentence case", "extension", "placeholder"]
        return echoes.contains { lowered.contains($0) } || matches(genericPattern, name)
    }

    // MARK: Helpers

    /// Splits "report.pdf" into ("report", "pdf") and "data.tar.gz" into ("data", "tar.gz"). A leading dot
    /// (".profile") isn't an extension.
    static func split(_ filename: String) -> (stem: String, extension: String?) {
        guard let dot = filename.lastIndex(of: "."), dot != filename.startIndex else { return (filename, nil) }
        let ext = String(filename[filename.index(after: dot)...])
        var stem = String(filename[..<dot])
        guard !ext.isEmpty, !ext.contains(" ") else { return (filename, nil) }
        if stem.lowercased().hasSuffix(".tar"), stem.count > 4 {
            stem.removeLast(4)
            return (stem, "tar.\(ext)")
        }
        return (stem, ext)
    }

    /// Whether the text after a suggestion's last dot is a file extension rather than part of the name
    /// ("v2.1" keeps its ".1").
    private static func looksLikeExtension(_ ext: String, original: String?) -> Bool {
        if let original, ext.lowercased() == original.lowercased() { return true }
        let ext = ext.lowercased().hasPrefix("tar.") ? String(ext.dropFirst(4)) : ext
        return (1...5).contains(ext.count) && ext.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
            && ext.contains(where: \.isLetter)
    }

    private static func trimEdges(_ name: String) -> String {
        var result = Substring(name.trimmingCharacters(in: .whitespaces))
        while result.first == "." || result.first == " " { result.removeFirst() }
        while result.last == "." || result.last == " " { result.removeLast() }
        return String(result)
    }

    private static func collapse(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
