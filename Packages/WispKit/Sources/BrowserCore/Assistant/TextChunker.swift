import Foundation

/// Splits page text into pieces small enough for the on-device model's context window, so a long page can be
/// summarized part by part. Splits where a reader would: between paragraphs, then between sentences.
public enum TextChunker {
    /// Collapses runs of spaces/tabs, keeps paragraph breaks (one blank line max), trims. Splits into chunks ≤ maxCharacters at paragraph boundaries, then sentence boundaries (". ", "? ", "! ", "。"), then a hard cut as a last resort. Returns at most maxChunks chunks (drops the rest). Never returns empty strings.
    public static func chunks(_ text: String, maxCharacters: Int, maxChunks: Int) -> [String] {
        guard maxCharacters > 0, maxChunks > 0 else { return [] }
        let clean = normalized(text)
        guard !clean.isEmpty else { return [] }

        var result: [String] = []
        var current = ""
        var currentCount = 0

        func flush() {
            let chunk = current.trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty { result.append(chunk) }
            current = ""
            currentCount = 0
        }
        func add(_ piece: String, separator: String) {
            let count = piece.count
            if currentCount == 0 {
                current = piece
                currentCount = count
            } else if currentCount + separator.count + count <= maxCharacters {
                current += separator + piece
                currentCount += separator.count + count
            } else {
                flush()
                current = piece
                currentCount = count
            }
        }

        for paragraph in clean.components(separatedBy: "\n\n") {
            if result.count >= maxChunks { break }
            if paragraph.count <= maxCharacters {
                add(paragraph, separator: "\n\n")
                continue
            }
            var separator = "\n\n"
            for sentence in sentences(paragraph) {
                if result.count >= maxChunks { break }
                let pieces = sentence.count <= maxCharacters ? [sentence] : hardCut(sentence, maxCharacters: maxCharacters)
                for piece in pieces {
                    add(piece, separator: separator)
                    separator = " "
                }
            }
        }
        flush()
        return Array(result.prefix(maxChunks))
    }

    /// Unifies line endings, collapses runs of spaces and tabs to one space, trims each line, allows at most one
    /// blank line in a row, and trims the whole text.
    static func normalized(_ text: String) -> String {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var lines: [String] = []
        var blank = false
        for rawLine in unified.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = ""
            var lastWasSpace = false
            for character in rawLine {
                if character == " " || character == "\t" || character == "\u{00A0}" {
                    if !lastWasSpace { line.append(" ") }
                    lastWasSpace = true
                } else {
                    line.append(character)
                    lastWasSpace = false
                }
            }
            line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                blank = true
            } else {
                if blank, !lines.isEmpty { lines.append("") }
                blank = false
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Sentences in `text`, each keeping its closing punctuation. The space after it is dropped.
    static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var pendingBreak = false
        for character in text {
            if pendingBreak, character.isWhitespace {
                let sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { result.append(sentence) }
                current = ""
                pendingBreak = false
                continue
            }
            pendingBreak = false
            current.append(character)
            if ".?!".contains(character) {
                pendingBreak = true
            } else if "。！？".contains(character) {
                let sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty { result.append(sentence) }
                current = ""
            }
        }
        let last = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !last.isEmpty { result.append(last) }
        return result
    }

    /// Cuts `text` into pieces of at most `maxCharacters`, at the last space when there is one.
    static func hardCut(_ text: String, maxCharacters: Int) -> [String] {
        var result: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            if rest.count <= maxCharacters {
                result.append(String(rest))
                break
            }
            let window = rest.prefix(maxCharacters)
            var end = window.endIndex
            if let space = window.lastIndex(where: \.isWhitespace), space > window.startIndex {
                end = space
            }
            let piece = rest[..<end].trimmingCharacters(in: .whitespaces)
            if !piece.isEmpty { result.append(piece) }
            rest = rest[end...].drop(while: \.isWhitespace)
        }
        return result
    }
}
