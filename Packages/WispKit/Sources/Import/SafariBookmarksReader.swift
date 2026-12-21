import Foundation

/// Reads Safari's `Bookmarks.plist`. The Favorites bar ("BookmarksBar") and Bookmarks menu ("BookmarksMenu")
/// are roots, so their names are left out of folder paths. History and Reading List entries are skipped.
enum SafariBookmarksReader {
    static let rootTitles: Set<String> = ["BookmarksBar", "BookmarksMenu"]
    private static let skippedTitles: Set<String> = ["com.apple.ReadingList", "History"]

    static func read(_ data: Data) throws -> [ImportedBookmark] {
        guard let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var result: [ImportedBookmark] = []
        for case let child as [String: Any] in (root["Children"] as? [Any]) ?? [] {
            walk(child, folder: [], topLevel: true, into: &result, depth: 0)
        }
        return result
    }

    private static func walk(_ node: [String: Any], folder: [String], topLevel: Bool,
                             into result: inout [ImportedBookmark], depth: Int) {
        guard depth < 64 else { return }
        let title = node["Title"] as? String ?? ""
        switch node["WebBookmarkType"] as? String {
        case "WebBookmarkTypeLeaf":
            guard let url = WebURL.make(node["URLString"] as? String) else { return }
            let name = (node["URIDictionary"] as? [String: Any])?["title"] as? String ?? title
            result.append(ImportedBookmark(title: name, url: url, folder: folder))
        case "WebBookmarkTypeList":
            if skippedTitles.contains(title) || node["WebBookmarkIdentifier"] as? String == "com.apple.ReadingList" {
                return
            }
            let path = topLevel && rootTitles.contains(title) ? folder : folder + [title]
            for case let child as [String: Any] in (node["Children"] as? [Any]) ?? [] {
                walk(child, folder: path, topLevel: false, into: &result, depth: depth + 1)
            }
        default:
            return  // WebBookmarkTypeProxy (History), separators…
        }
    }
}
