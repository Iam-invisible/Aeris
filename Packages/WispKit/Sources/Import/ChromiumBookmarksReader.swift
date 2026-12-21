import Foundation

/// Reads a Chromium-family `Bookmarks` file (JSON). The three roots (bookmarks bar, other, synced/mobile)
/// are left out of each bookmark's folder path, so "Bookmarks bar ▸ Work ▸ x" imports as "Work ▸ x".
enum ChromiumBookmarksReader {
    static func read(_ data: Data) throws -> [ImportedBookmark] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let roots = json["roots"] as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        var result: [ImportedBookmark] = []
        for key in ["bookmark_bar", "other", "synced"] {
            guard let root = roots[key] as? [String: Any] else { continue }
            walk(root["children"], folder: [], into: &result)
        }
        return result
    }

    private static func walk(_ children: Any?, folder: [String], into result: inout [ImportedBookmark]) {
        for case let node as [String: Any] in (children as? [Any]) ?? [] {
            switch node["type"] as? String {
            case "url":
                if let url = WebURL.make(node["url"] as? String) {
                    result.append(ImportedBookmark(title: node["name"] as? String ?? "", url: url, folder: folder))
                }
            case "folder":
                walk(node["children"], folder: folder + [node["name"] as? String ?? ""], into: &result)
            default:
                continue
            }
        }
    }
}
