import Foundation

/// Takes what shouldn't be on disk out of a tab's saved page state (`TabSnapshot.interactionState`).
///
/// Why: WebKit's state holds every form the tab sent, as plain text, **passwords included**. Pages like that lose their
/// place in the tab's back list, in the session file and in Rewind. It also holds what was typed into fields and not
/// sent, though never password fields. The session file keeps that: it's about the tabs you have open, and it's how
/// half-written text comes back. Rewind keeps states for up to a month, so there those pages go too, and sensitive ones
/// (`PageTextPolicy`). The other pages keep their place, with their scroll positions.
///
/// The state's format isn't documented: a 4-byte header, then a property list with the visited pages. Nothing is ever
/// added to it, only whole pages taken out, and anything that doesn't look as expected is dropped entirely. The tab
/// then comes back by its address.
public enum SavedPageState {
    private static let headerLength = 4
    /// The kinds of form a page can send, in either of the two ways WebKit could write them.
    private static let sentForms: [Data] = ["application/x-www-form-urlencoded", "multipart/form-data", "text/plain"]
        .flatMap { [Data($0.utf8), $0.data(using: .utf16LittleEndian)!] }
    private static let fieldsMarker = "WebKit serialized form state".data(using: .utf16LittleEndian)!
    /// Fields you type in, as WebKit lists them. Untouched ones are listed too, with a "0" after the kind.
    private static let typedFields: [Data] = ["text", "textarea", "search", "email", "tel", "url", "number"].map(written)
    private static let noValues = written("0")

    /// A word the way WebKit writes it: its length in bytes, then its letters in UTF-16.
    private static func written(_ word: String) -> Data {
        let letters = word.data(using: .utf16LittleEndian)!
        return withUnsafeBytes(of: UInt64(letters.count).littleEndian) { Data($0) } + letters
    }

    /// The state without pages that hold a sent form, for the session file. Most states have none and come back as they
    /// are after a quick look. Nil when the page it's on is one, or when it has one but can't be read.
    public static func withoutSentForms(_ state: Data) -> Data? {
        hasSentForm(state) ? removing(from: state, keeping: { data, _ in !hasSentForm(data) }) : state
    }

    /// The state without private pages, for Rewind: sent forms, typed text and sensitive sites. Nil when the page it's on is one, or when it can't
    /// be read.
    public static func cleaned(_ state: Data) -> Data? {
        removing(from: state, keeping: { !hasSentForm($0) && !hasTypedText($0) && !isSensitive(URL(string: $1)) })
    }

    private static func hasSentForm(_ data: Data) -> Bool { sentForms.contains { data.range(of: $0) != nil } }
    private static func hasTypedText(_ data: Data) -> Bool {
        guard data.range(of: fieldsMarker) != nil else { return false }
        return typedFields.contains { kind in
            var from = data.startIndex
            while let field = data.range(of: kind, in: from..<data.endIndex) {
                // The next word is how many values the field has. Anything but a "0" right there counts as typed.
                let next = field.upperBound..<min(field.upperBound + 24, data.endIndex)
                if data.range(of: noValues, in: next) == nil { return true }
                from = field.upperBound
            }
            return false
        }
    }

    /// The state with only the pages `mayKeep` (given a page's data and address) says yes to.
    private static func removing(from state: Data, keeping mayKeep: (Data, String) -> Bool) -> Data? {
        func mayKeepEntry(_ entry: NSDictionary) -> Bool {
            guard let address = entry["SessionHistoryEntryURL"] as? String, let data = entry["SessionHistoryEntryData"] as? Data
            else { return false }
            return mayKeep(data, address)
        }
        guard state.count > headerLength,
              let root = try? PropertyListSerialization.propertyList(from: Data(state.dropFirst(headerLength)),
                                                                     options: .mutableContainers, format: nil) as? NSMutableDictionary,
              let history = root["SessionHistory"] as? NSMutableDictionary,
              let entries = history["SessionHistoryEntries"] as? [NSDictionary],
              let current = history["SessionHistoryCurrentIndex"] as? Int, entries.indices.contains(current),
              mayKeepEntry(entries[current]) else { return nil }
        let kept = entries.indices.filter { mayKeepEntry(entries[$0]) }
        guard kept.count < entries.count else { return state }
        history["SessionHistoryEntries"] = kept.map { entries[$0] } as NSArray
        history["SessionHistoryCurrentIndex"] = kept.firstIndex(of: current)!
        guard let data = try? PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0) else { return nil }
        return state.prefix(headerLength) + data
    }

    /// Web pages Wisp wouldn't remember the words of. Local pages are fine here: only addresses and scroll positions stay.
    static func isSensitive(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return PageTextPolicy.looksSensitive(url)
    }
}
