import Foundation

/// Names a new web app: a short name from the page title ("Inbox (3) - someone - Gmail" → "Gmail"), and a file
/// name for its launcher that is safe on disk and doesn't collide with an app already there.
public enum WebAppNaming {
    private static let separators = [" - ", " | ", " — ", " – ", " · "]
    private static let maxSegmentLength = 24

    /// The suggested app name: the last part of the page title when it's short, else the site's name from the
    /// host ("figma.com" → "Figma").
    public static func suggestedName(title: String?, host: String) -> String {
        var title = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        title = stripLeadingCount(title)
        var segments = [title]
        for separator in separators {
            segments = segments.flatMap { $0.components(separatedBy: separator) }
        }
        segments = segments.map { stripTrailingCount($0.trimmingCharacters(in: .whitespaces)) }.filter { !$0.isEmpty }
        if let last = segments.last, last.count <= maxSegmentLength { return last }
        return name(fromHost: host)
    }

    /// The launcher's file name, "Name.app": "/" and ":" become "-", leading dots are dropped, at most 60
    /// characters, and " 2", " 3"… is added when that name (any case) is in `existing`.
    public static func fileName(for name: String, existing: Set<String>) -> String {
        var base = String(name.map { $0 == "/" || $0 == ":" ? "-" : $0 }.filter { !$0.isNewline && $0 != "\0" })
        base = base.trimmingCharacters(in: .whitespaces)
        while base.hasPrefix(".") { base.removeFirst() }
        base = String(base.trimmingCharacters(in: .whitespaces).prefix(60)).trimmingCharacters(in: .whitespaces)
        if base.isEmpty { base = "Web App" }
        let taken = Set(existing.map { $0.lowercased() })
        var candidate = base + ".app"
        var number = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(base) \(number).app"
            number += 1
        }
        return candidate
    }

    /// "figma.com" → "Figma", "www.example.co.uk" → "Example". IP addresses stay as they are.
    private static func name(fromHost host: String) -> String {
        let site = LoginSite.site(forHost: host.trimmingCharacters(in: .whitespaces))
        guard !site.isEmpty else { return "Web App" }
        if site.contains(":") || site.allSatisfy({ $0.isNumber || $0 == "." }) { return site }
        let label = site.split(separator: ".").first.map(String.init) ?? site
        return label.prefix(1).uppercased() + label.dropFirst()
    }

    /// Drops an unread count at the start: "(3) Inbox" → "Inbox", "[12] Chat" → "Chat".
    private static func stripLeadingCount(_ text: String) -> String {
        guard let open = text.first, open == "(" || open == "[" else { return text }
        let close: Character = open == "(" ? ")" : "]"
        guard let end = text.firstIndex(of: close) else { return text }
        let inside = text[text.index(after: text.startIndex)..<end]
        guard !inside.isEmpty, inside.allSatisfy({ $0.isNumber || $0 == "+" }) else { return text }
        return text[text.index(after: end)...].trimmingCharacters(in: .whitespaces)
    }

    /// Drops an unread count at the end: "Messenger (99+)" → "Messenger".
    private static func stripTrailingCount(_ text: String) -> String {
        guard let close = text.last, close == ")" || close == "]" else { return text }
        let open: Character = close == ")" ? "(" : "["
        guard let start = text.lastIndex(of: open) else { return text }
        let inside = text[text.index(after: start)..<text.index(before: text.endIndex)]
        guard !inside.isEmpty, inside.allSatisfy({ $0.isNumber || $0 == "+" }) else { return text }
        let rest = text[..<start].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? text : rest
    }
}
