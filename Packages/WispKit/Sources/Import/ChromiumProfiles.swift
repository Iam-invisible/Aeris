import Foundation

/// Finds the profiles inside a Chromium-family "User Data" folder.
///
/// Names come from `Local State` (`profile.info_cache`: folder name → display name). Folders that hold a
/// `Bookmarks` or `History` file but aren't listed there are added too, and so is the root folder itself,
/// because older Opera builds keep the profile's files directly in it.
enum ChromiumProfiles {
    static func find(in root: URL) -> [BrowserProfile] {
        let fm = FileManager.default
        var names: [String: String] = [:]
        if let data = try? Data(contentsOf: root.appendingPathComponent("Local State")),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let cache = (json["profile"] as? [String: Any])?["info_cache"] as? [String: Any] {
            for (folder, info) in cache {
                names[folder] = ((info as? [String: Any])?["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                    ?? folder
            }
        }

        var profiles: [BrowserProfile] = []
        var seen = Set<String>()
        func add(_ folder: URL, name: String) {
            let path = folder.standardizedFileURL.path
            guard !seen.contains(path), hasData(folder) else { return }
            seen.insert(path)
            profiles.append(BrowserProfile(name: name, folder: folder))
        }

        for folderName in names.keys.sorted(by: order) {
            let name = names[folderName] ?? folderName
            let folder = root.appendingPathComponent(folderName, isDirectory: true)
            if fm.fileExists(atPath: folder.path) {
                add(folder, name: name)
            } else if folderName == root.lastPathComponent {
                add(root, name: name)  // Opera: the profile *is* the root folder.
            }
        }
        let children = (try? fm.contentsOfDirectory(atPath: root.path)) ?? []
        for child in children.sorted(by: order) where child != "System Profile" && child != "Guest Profile" {
            add(root.appendingPathComponent(child, isDirectory: true), name: child)
        }
        add(root, name: "Default")
        return profiles
    }

    static func hasData(_ folder: URL) -> Bool {
        let fm = FileManager.default
        return ["Bookmarks", "History"].contains { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    /// "Default" first, then "Profile 1", "Profile 2", "Profile 10" in natural order.
    private static func order(_ a: String, _ b: String) -> Bool {
        if a == "Default" { return b != "Default" }
        if b == "Default" { return false }
        return a.localizedStandardCompare(b) == .orderedAscending
    }
}
