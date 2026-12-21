import Foundation

/// Reads the "Netscape bookmark file" (`bookmarks.html`) that every browser can export: Safari's
/// File ▸ Export Bookmarks, Chrome, Firefox, Edge. It's the fallback when Wisp can't read a browser's files.
///
/// The format is loose HTML (unclosed `<DT>` and `<p>`), so this scans tags instead of parsing a DOM:
/// `<H3>` names the next `<DL>` folder, `<A HREF>` is a bookmark, `</DL>` closes a folder. The toolbar and
/// "Other bookmarks" folders (marked `PERSONAL_TOOLBAR_FOLDER` / `UNFILED_BOOKMARKS_FOLDER`) are roots, so
/// their names are left out of folder paths like the native readers do.
public enum BookmarksHTMLImporter {
    public static func read(_ data: Data) -> [ImportedBookmark] {
        let html = String(decoding: data, as: UTF8.self)
        guard let tagPattern = try? NSRegularExpression(pattern: #"<\s*(/?)\s*([A-Za-z][A-Za-z0-9]*)([^>]*)>"#) else {
            return []
        }
        let text = html as NSString
        let matches = tagPattern.matches(in: html, range: NSRange(location: 0, length: text.length))

        var result: [ImportedBookmark] = []
        var stack: [String?] = []           // Open <DL> folders; nil for roots and the top-level list.
        var pendingFolder: String??         // Set by </H3>, consumed by the next <DL>.
        var open: (tag: String, attributes: [String: String], start: Int)?

        for match in matches {
            let closing = text.substring(with: match.range(at: 1)) == "/"
            let tag = text.substring(with: match.range(at: 2)).uppercased()
            if let current = open, closing, tag == current.tag {
                let inner = text.substring(with: NSRange(location: current.start,
                                                         length: match.range.location - current.start))
                let title = decodeEntities(stripTags(inner)).trimmingCharacters(in: .whitespacesAndNewlines)
                if tag == "H3" {
                    let isRoot = current.attributes["PERSONAL_TOOLBAR_FOLDER"]?.lowercased() == "true"
                        || current.attributes["UNFILED_BOOKMARKS_FOLDER"]?.lowercased() == "true"
                    pendingFolder = .some(isRoot ? nil : title)
                } else if let href = current.attributes["HREF"], let url = WebURL.make(decodeEntities(href)) {
                    result.append(ImportedBookmark(title: title, url: url, folder: stack.compactMap { $0 }))
                }
                open = nil
                continue
            }
            switch (tag, closing) {
            case ("H3", false), ("A", false):
                if tag == "A" { pendingFolder = nil }
                open = (tag, attributes(text.substring(with: match.range(at: 3))), match.range.location + match.range.length)
            case ("DL", false):
                stack.append(pendingFolder ?? nil)
                pendingFolder = nil
            case ("DL", true):
                if !stack.isEmpty { stack.removeLast() }
                pendingFolder = nil
            default:
                continue
            }
        }
        return result
    }

    private static let attributePattern = try? NSRegularExpression(
        pattern: #"([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))"#)

    /// Attribute names uppercased → raw (still entity-encoded) values.
    static func attributes(_ text: String) -> [String: String] {
        guard let attributePattern else { return [:] }
        let ns = text as NSString
        var result: [String: String] = [:]
        for match in attributePattern.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: match.range(at: 1)).uppercased()
            for group in 2 ... 4 where match.range(at: group).location != NSNotFound {
                result[name] = ns.substring(with: match.range(at: group))
                break
            }
        }
        return result
    }

    private static func stripTags(_ text: String) -> String {
        text.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
    ]

    /// Decodes `&amp; &lt; &gt; &quot; &apos; &nbsp;` and numeric (`&#39;`, `&#x27;`) entities.
    /// Unknown entities are left as they are.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var output = ""
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            guard character == "&", let semicolon = text[index...].prefix(12).firstIndex(of: ";") else {
                output.append(character)
                index = text.index(after: index)
                continue
            }
            let name = text[text.index(after: index) ..< semicolon]
            if let decoded = decodeEntity(name) {
                output += decoded
                index = text.index(after: semicolon)
            } else {
                output.append(character)
                index = text.index(after: index)
            }
        }
        return output
    }

    private static func decodeEntity(_ name: Substring) -> String? {
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let value = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            return value.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[name.lowercased()]
    }
}
