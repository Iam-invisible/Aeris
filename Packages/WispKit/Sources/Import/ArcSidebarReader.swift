import Foundation

/// Reads Arc's Spaces, their tabs and the favorites row from `StorableSidebar.json` (next to Arc's "User Data").
///
/// Shape (checked against Arc 1.173): `sidebar.containers[]` has one container with `spaces`, `items` and
/// `topAppsContainerIDs`. Arc encodes those as flat arrays alternating `id, object` (objects also carry their
/// `id`). Each Space lists `containerIDs` as `"pinned", id, "unpinned", id`; each item has `childrenIds` and
/// `data` that is a `tab` (`savedURL`, `savedTitle`), a `list` (folder), a `splitView` or an `itemContainer`.
/// Spaces and favorites belong to a profile: `{"default": true}` or
/// `{"custom": {"_0": {"directoryBasename": "Profile 1"}}}`.
enum ArcSidebarReader {
    struct Result: Equatable {
        var spaces: [ImportedTabGroup] = []
        var favorites: [ImportedBookmark] = []
    }

    /// `profileFolder` is the Chromium folder name ("Default", "Profile 1") whose Spaces to return.
    static func read(_ data: Data, profileFolder: String) throws -> Result {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let containers = (json["sidebar"] as? [String: Any])?["containers"] as? [Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard let container = containers.lazy.compactMap({ $0 as? [String: Any] })
            .first(where: { $0["spaces"] != nil && $0["items"] != nil }) else { return Result() }

        let items = objectsByID(container["items"])
        var result = Result()

        for space in objects(container["spaces"]) where belongs(space["profile"], to: profileFolder) {
            var tabs: [ImportedTab] = []
            for (kind, id) in pairs(space["containerIDs"]) {
                guard let kind = kind as? String, kind == "pinned" || kind == "unpinned",
                      let id = id as? String, let root = items[id] else { continue }
                collectTabs(under: root, items: items, pinned: kind == "pinned", into: &tabs)
            }
            guard !tabs.isEmpty else { continue }
            let title = (space["title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            result.spaces.append(ImportedTabGroup(name: title, emoji: emoji(space), tabs: tabs))
        }

        for (profile, id) in pairs(container["topAppsContainerIDs"]) where belongs(profile, to: profileFolder) {
            guard let id = id as? String, let root = items[id] else { continue }
            var tabs: [ImportedTab] = []
            collectTabs(under: root, items: items, pinned: true, into: &tabs)
            result.favorites += tabs.map { ImportedBookmark(title: $0.title, url: $0.url, folder: [], isFavorite: true) }
        }
        return result
    }

    /// Depth first through folders and split views, so a folder's tabs land in the Space in sidebar order.
    private static func collectTabs(under item: [String: Any], items: [String: [String: Any]], pinned: Bool,
                                    into tabs: inout [ImportedTab], depth: Int = 0) {
        guard depth < 64 else { return }  // Guard against cycles in a damaged file.
        if let tab = (item["data"] as? [String: Any])?["tab"] as? [String: Any] {
            if let url = WebURL.make(tab["savedURL"] as? String) {
                let custom = (item["title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                tabs.append(ImportedTab(url: url, title: custom ?? tab["savedTitle"] as? String ?? "", isPinned: pinned))
            }
            return
        }
        for case let child as String in (item["childrenIds"] as? [Any]) ?? [] {
            guard let next = items[child] else { continue }
            collectTabs(under: next, items: items, pinned: pinned, into: &tabs, depth: depth + 1)
        }
    }

    /// Arc stores either an emoji (`emoji_v2` string, or `emoji` as a string or code point) or an SF Symbol
    /// name (`icon`). Only emoji are returned: a symbol name isn't something Wisp can show as text.
    private static func emoji(_ space: [String: Any]) -> String? {
        guard let icon = (space["customInfo"] as? [String: Any])?["iconType"] as? [String: Any] else { return nil }
        if let text = icon["emoji_v2"] as? String, !text.isEmpty { return text }
        if let text = icon["emoji"] as? String, !text.isEmpty { return text }
        if let code = (icon["emoji"] as? NSNumber)?.uint32Value, let scalar = Unicode.Scalar(code) {
            return String(Character(scalar))
        }
        return nil
    }

    private static func belongs(_ profile: Any?, to folder: String) -> Bool {
        guard let profile = profile as? [String: Any] else { return folder == "Default" }
        if profile["default"] != nil { return folder == "Default" }
        if let custom = profile["custom"] as? [String: Any],
           let info = custom["_0"] as? [String: Any],
           let basename = info["directoryBasename"] as? String {
            return basename == folder
        }
        return false
    }

    /// Dictionaries in an Arc array (skipping the id strings between them).
    private static func objects(_ value: Any?) -> [[String: Any]] {
        ((value as? [Any]) ?? []).compactMap { $0 as? [String: Any] }
    }

    private static func objectsByID(_ value: Any?) -> [String: [String: Any]] {
        var byID: [String: [String: Any]] = [:]
        let array = (value as? [Any]) ?? []
        for (index, element) in array.enumerated() {
            guard let object = element as? [String: Any] else { continue }
            if let id = object["id"] as? String {
                byID[id] = object
            } else if index > 0, let id = array[index - 1] as? String {
                byID[id] = object
            }
        }
        return byID
    }

    /// `[a, b, c, d]` → `[(a, b), (c, d)]`.
    private static func pairs(_ value: Any?) -> [(Any, Any)] {
        let array = (value as? [Any]) ?? []
        return stride(from: 0, to: array.count - 1, by: 2).map { (array[$0], array[$0 + 1]) }
    }
}
