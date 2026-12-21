import Foundation

/// Reads Orion (Kagi) profiles, bookmarks and history.
///
/// Layout (checked against Orion 1.1): `Orion/profiles` is a plist with `defaults` (the main profile)
/// and `profiles[]`, each with an `identifier` that names the profile's folder (`Defaults`, or a UUID).
/// Each folder has `favourites.plist` (bookmarks: a dictionary of id → `{id, parentId, index, title, type
/// ("folder"/"bookmark"), url}`; ids "0"–"3" are Orion's managed root, Bookmarks Bar, Bookmarks and Favorites
/// folders) and `history` (SQLite, `history_items` with text UTC timestamps).
/// Not read: open tabs (`browser_session_state.plist` is a keyed archive of Orion's own classes, too
/// version-specific to rely on) and the Reading List.
enum OrionReader {
    static func profiles(in root: URL) -> [BrowserProfile] {
        let fm = FileManager.default
        var result: [BrowserProfile] = []
        var seen = Set<String>()
        func add(identifier: String?, name: String?) {
            guard let identifier, !identifier.isEmpty, !identifier.contains("/"), !seen.contains(identifier) else { return }
            let folder = root.appendingPathComponent(identifier, isDirectory: true)
            guard hasData(folder) else { return }
            seen.insert(identifier)
            result.append(BrowserProfile(name: name.flatMap { $0.isEmpty ? nil : $0 } ?? "Default", folder: folder))
        }
        if let data = fm.contents(atPath: root.appendingPathComponent("profiles").path),
           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            if let defaults = plist["defaults"] as? [String: Any] {
                add(identifier: defaults["identifier"] as? String, name: defaults["name"] as? String)
            }
            for case let profile as [String: Any] in (plist["profiles"] as? [Any]) ?? [] {
                add(identifier: profile["identifier"] as? String, name: profile["name"] as? String)
            }
        }
        add(identifier: "Defaults", name: "Default")
        return result
    }

    static func hasData(_ folder: URL) -> Bool {
        let fm = FileManager.default
        return ["favourites.plist", "history"].contains { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    /// Orion's built-in folders, left out of folder paths.
    static let managedIDs: Set<String> = ["0", "1", "2", "3"]

    static func bookmarks(_ data: Data) throws -> [ImportedBookmark] {
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        struct Entry {
            var id: String
            var parent: String?
            var index: Int
            var title: String
            var isFolder: Bool
            var url: String?
            var managed: Bool
        }
        var children: [String: [Entry]] = [:]
        var roots: [Entry] = []
        for (key, value) in plist {
            guard let value = value as? [String: Any] else { continue }
            let id = value["id"] as? String ?? key
            let entry = Entry(id: id, parent: value["parentId"] as? String,
                              index: (value["index"] as? NSNumber)?.intValue ?? 0,
                              title: value["title"] as? String ?? "", isFolder: value["type"] as? String == "folder",
                              url: value["url"] as? String,
                              managed: managedIDs.contains(id) || value["unmodifiable"] != nil)
            if let parent = entry.parent, plist[parent] != nil {
                children[parent, default: []].append(entry)
            } else {
                roots.append(entry)
            }
        }
        func sorted(_ entries: [Entry]) -> [Entry] { entries.sorted { ($0.index, $0.id) < ($1.index, $1.id) } }

        var result: [ImportedBookmark] = []
        func walk(_ entry: Entry, folder: [String], depth: Int) {
            guard depth < 64 else { return }
            if entry.isFolder {
                let path = entry.managed ? folder : folder + [entry.title]
                for child in sorted(children[entry.id] ?? []) { walk(child, folder: path, depth: depth + 1) }
            } else if let url = WebURL.make(entry.url) {
                result.append(ImportedBookmark(title: entry.title, url: url, folder: folder))
            }
        }
        for root in sorted(roots) { walk(root, folder: [], depth: 0) }
        return result
    }

    static func history(_ file: URL, limit: Int) throws -> [ImportedVisit] {
        try SQLiteSnapshot.read(file) { db in
            let sql = """
            SELECT URL, TITLE, VISIT_COUNT, TYPED_COUNT, LAST_VISIT_TIME FROM history_items
            WHERE URL LIKE 'http://%' OR URL LIKE 'https://%'
            ORDER BY LAST_VISIT_TIME DESC LIMIT \(max(0, limit))
            """
            var visits: [ImportedVisit] = []
            try db.rows(sql) { row in
                guard let url = WebURL.make(row.text(0)), let text = row.text(4),
                      let date = ImportDates.sqliteTimestamp(text) else { return }
                visits.append(ImportedVisit(url: url, title: row.text(1) ?? "", visitCount: Int(row.int(2)),
                                            typedCount: Int(row.int(3)), lastVisit: date))
            }
            return visits
        } ?? []
    }
}
