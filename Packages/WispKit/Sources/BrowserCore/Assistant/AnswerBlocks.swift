import Foundation

/// One piece of an assistant answer, as the panel lays it out.
public enum AnswerBlock: Equatable, Sendable {
    /// A "## Title" line, or a short line in bold on its own ("**Pros**", "Pros:").
    case heading(String)
    case paragraph(String)
    /// A list item ("- ", "* ", "• "); `depth` is 0 at the left, 1 when indented.
    case bullet(String, depth: Int)
    /// A numbered item ("1. ", "2) "), keeping the model's own number.
    case numbered(Int, String)
    case quote(String)
    /// A fenced code block (```), without the fences. Still open while the answer is being written.
    case code(String)
    /// A "---" line.
    case divider
}

/// Splits the on-device model's Markdown-ish answers into blocks the panel can style: lists get their own
/// markers and indents, headings stand out, code sits in a box. Inline styling (bold, italics, `code`) is
/// left in each block's text for `AttributedString(markdown:)`.
///
/// Why: the model writes Markdown, but shown as one run of text its bullets and headings read as a wall.
/// Tolerant on purpose: the answer is parsed again as it streams in, so a half-written last line must still
/// come out sensibly.
public enum AnswerBlocks {
    public static func parse(_ text: String) -> [AnswerBlock] {
        var blocks: [AnswerBlock] = []
        var paragraph: [String] = []
        var code: [String]?

        func flushParagraph() {
            let joined = paragraph.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            if !joined.isEmpty { blocks.append(.paragraph(joined)) }
            paragraph = []
        }

        for raw in text.components(separatedBy: .newlines) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if var lines = code {
                if trimmed.hasPrefix("```") {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    lines.append(raw)
                    code = lines
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flushParagraph()
                code = []
                continue
            }
            if trimmed.isEmpty {
                flushParagraph()
                continue
            }
            if let block = lineBlock(raw: raw, trimmed: trimmed) {
                flushParagraph()
                blocks.append(block)
            } else {
                paragraph.append(trimmed)
            }
        }
        flushParagraph()
        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        return mergingQuotes(blocks)
    }

    /// A line that is a block of its own, or nil for paragraph text.
    private static func lineBlock(raw: String, trimmed: String) -> AnswerBlock? {
        if trimmed.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }), trimmed.count >= 3 { return .divider }
        if trimmed.hasPrefix("#") {
            let title = trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : .heading(title)
        }
        if trimmed.hasPrefix(">") {
            return .quote(trimmed.dropFirst().trimmingCharacters(in: .whitespaces))
        }
        for marker in ["- ", "* ", "• ", "· ", "– "] where trimmed.hasPrefix(marker) {
            let item = trimmed.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
            return .bullet(item, depth: indent(of: raw) >= 2 ? 1 : 0)
        }
        if let numbered = numbered(trimmed) { return numbered }
        if let heading = boldHeading(trimmed) { return .heading(heading) }
        return nil
    }

    /// "3. Text" or "3) Text".
    private static func numbered(_ line: String) -> AnswerBlock? {
        let digits = line.prefix(while: \.isNumber)
        guard !digits.isEmpty, digits.count <= 3, let number = Int(digits) else { return nil }
        let rest = line.dropFirst(digits.count)
        guard let mark = rest.first, mark == "." || mark == ")", rest.dropFirst().first == " " else { return nil }
        return .numbered(number, rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    /// "**Pros**" or "**Pros:**" alone on a line, or a short "Pros:" line, reads as a heading.
    private static func boldHeading(_ line: String) -> String? {
        if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4 {
            let inner = String(line.dropFirst(2).dropLast(2))
            guard !inner.contains("**") else { return nil }
            return inner.hasSuffix(":") ? String(inner.dropLast()) : inner
        }
        if line.hasSuffix(":"), line.count <= 40, !line.contains(". "), line.split(separator: " ").count <= 5 {
            return String(line.dropLast())
        }
        return nil
    }

    private static func indent(of line: String) -> Int {
        line.prefix(while: { $0 == " " || $0 == "\t" }).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }

    /// Several "> " lines in a row are one quote.
    private static func mergingQuotes(_ blocks: [AnswerBlock]) -> [AnswerBlock] {
        var result: [AnswerBlock] = []
        for block in blocks {
            if case .quote(let text) = block, case .quote(let previous)? = result.last {
                result[result.count - 1] = .quote(previous + " " + text)
            } else {
                result.append(block)
            }
        }
        return result
    }
}

/// A stretch of a block's text with one style, for places that can't use `AttributedString(markdown:)`
/// (Reader's summary card is HTML).
public struct AnswerInlineRun: Equatable, Sendable {
    public var text: String
    public var bold = false
    public var italic = false
    public var code = false

    public init(_ text: String, bold: Bool = false, italic: Bool = false, code: Bool = false) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.code = code
    }
}

public extension AnswerBlocks {
    /// Splits `**bold**`, `*italic*` (or `_italic_`) and `` `code` `` out of a block's text. Markers are taken as
    /// switches, so a half-written answer's open marker styles the rest of the line, like Markdown editors do.
    /// Inside code, the other markers are plain text.
    static func inlineRuns(_ text: String) -> [AnswerInlineRun] {
        var runs: [AnswerInlineRun] = []
        var current = AnswerInlineRun("")
        func push() {
            if !current.text.isEmpty { runs.append(current) }
            current.text = ""
        }
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if character == "`" {
                push()
                current.code.toggle()
                index = next
                continue
            }
            if !current.code {
                if character == "*", next < text.endIndex, text[next] == "*" {
                    push()
                    current.bold.toggle()
                    index = text.index(after: next)
                    continue
                }
                // A lone * or _ is italics only at a word's edge (not "2*3" or "snake_case").
                if character == "*" || character == "_" {
                    let before = index > text.startIndex ? text[text.index(before: index)] : " "
                    let after = next < text.endIndex ? text[next] : " "
                    let opens = !current.italic && !after.isWhitespace && !before.isLetter && !before.isNumber
                    let closes = current.italic && !before.isWhitespace && !after.isLetter && !after.isNumber
                    if opens || closes {
                        push()
                        current.italic.toggle()
                        index = next
                        continue
                    }
                }
            }
            current.text.append(character)
            index = next
        }
        push()
        return runs
    }
}
