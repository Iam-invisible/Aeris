import Foundation

/// Reads an unread count from a page title ("(3) Inbox", "[12] Chat", "Messenger (99+)") so a web app's Dock
/// icon can show a badge. Most web mail and chat apps put the count in the title, which needs no page script.
public enum BadgeCount {
    /// The first bracketed count in `title`, or nil when there's none. Zero means no badge, and numbers of 1000
    /// or more are treated as something else (a year, say) rather than a count.
    public static func from(title: String) -> Int? {
        var index = title.startIndex
        while index < title.endIndex {
            let open = title[index]
            index = title.index(after: index)
            guard open == "(" || open == "[" else { continue }
            let close: Character = open == "(" ? ")" : "]"
            var cursor = index
            var digits = ""
            while cursor < title.endIndex, title[cursor].isASCII, title[cursor].isNumber, digits.count < 6 {
                digits.append(title[cursor])
                cursor = title.index(after: cursor)
            }
            guard !digits.isEmpty, cursor < title.endIndex else { continue }
            if title[cursor] == "+" { cursor = title.index(after: cursor) }
            guard cursor < title.endIndex, title[cursor] == close, let value = Int(digits) else { continue }
            if value > 0, value < 1000 { return value }
        }
        return nil
    }

    /// The badge text: nil for no count or zero, "99+" above 99.
    public static func label(_ count: Int?) -> String? {
        guard let count, count > 0 else { return nil }
        return count > 99 ? "99+" : "\(count)"
    }
}
