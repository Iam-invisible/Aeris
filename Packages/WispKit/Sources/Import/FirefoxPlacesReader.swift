import Foundation

/// Reads bookmarks and history from a Firefox-format `places.sqlite` (Firefox, Zen).
/// Open tabs aren't read: `sessionstore.jsonlz4` uses Mozilla's own LZ4 framing.
enum FirefoxPlacesReader {
    /// Firefox's built-in roots. They're left out of folder paths; everything under "tags" is skipped
    /// (tags are stored as folders holding copies of tagged bookmarks).
    static let rootGUIDs: Set<String> = ["root________", "menu________", "toolbar_____", "unfiled_____", "mobile______"]
    static let tagsGUID = "tags________"

    static func history(_ file: URL, limit: Int) throws -> [ImportedVisit] {
        try SQLiteSnapshot.read(file) { db in
            let sql = """
            SELECT url, title, visit_count, typed, last_visit_date FROM moz_places
            WHERE hidden = 0 AND last_visit_date > 0 AND (url LIKE 'http://%' OR url LIKE 'https://%')
            ORDER BY last_visit_date DESC LIMIT \(max(0, limit))
            """
            var visits: [ImportedVisit] = []
            try db.rows(sql) { row in
                guard let url = WebURL.make(row.text(0)) else { return }
                visits.append(ImportedVisit(url: url, title: row.text(1) ?? "", visitCount: Int(row.int(2)),
                                            typedCount: Int(row.int(3)), lastVisit: ImportDates.firefox(row.int(4))))
            }
            return visits
        } ?? []
    }

    private struct Node {
        var id: Int64
        var type: Int64
        var parent: Int64
        var title: String
        var guid: String
        var url: String?
    }

    static func bookmarks(_ file: URL) throws -> [ImportedBookmark] {
        try SQLiteSnapshot.read(file) { db in
            let sql = """
            SELECT b.id, b.type, b.parent, COALESCE(b.title, ''), COALESCE(b.guid, ''), p.url, COALESCE(p.title, '')
            FROM moz_bookmarks b LEFT JOIN moz_places p ON b.fk = p.id
            ORDER BY b.parent, b.position
            """
            var children: [Int64: [Node]] = [:]
            var ids = Set<Int64>()
            try db.rows(sql) { row in
                var title = row.text(3) ?? ""
                if title.isEmpty, row.int(1) == 1 { title = row.text(6) ?? "" }
                let node = Node(id: row.int(0), type: row.int(1), parent: row.int(2), title: title,
                                guid: row.text(4) ?? "", url: row.text(5))
                children[node.parent, default: []].append(node)
                ids.insert(node.id)
            }
            // Top level: the root folder's children (or orphans whose parent is missing).
            let tops = children.keys.filter { !ids.contains($0) }.sorted().flatMap { children[$0] ?? [] }
            var result: [ImportedBookmark] = []
            for top in tops.sorted(by: { rootRank($0.guid) < rootRank($1.guid) }) {
                walk(top, folder: [], children: children, into: &result, depth: 0)
            }
            return result
        } ?? []
    }

    /// Toolbar first, like Chrome's bookmarks bar, then the menu, other bookmarks and mobile.
    private static func rootRank(_ guid: String) -> Int {
        ["toolbar_____", "menu________", "unfiled_____", "mobile______"].firstIndex(of: guid) ?? 4
    }

    private static func walk(_ node: Node, folder: [String], children: [Int64: [Node]],
                             into result: inout [ImportedBookmark], depth: Int) {
        guard depth < 64, node.guid != tagsGUID else { return }
        switch node.type {
        case 1:
            if let url = WebURL.make(node.url) {
                result.append(ImportedBookmark(title: node.title, url: url, folder: folder))
            }
        case 2:
            let path = rootGUIDs.contains(node.guid) ? folder : folder + [node.title]
            let sortedChildren = node.guid == "root________"
                ? (children[node.id] ?? []).sorted { rootRank($0.guid) < rootRank($1.guid) }
                : children[node.id] ?? []
            for child in sortedChildren {
                walk(child, folder: path, children: children, into: &result, depth: depth + 1)
            }
        default:
            return  // 3 = separator
        }
    }
}
