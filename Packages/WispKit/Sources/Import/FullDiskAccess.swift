import Foundation

/// Whether macOS lets Wisp read other apps' protected data. Safari's folder is the canary: without Full Disk
/// Access, even opening `~/Library/Safari/Bookmarks.plist` for reading fails, so the UI can ask before importing.
public enum FullDiskAccess {
    /// True when Wisp can read ~/Library/Safari.
    public static func isGranted(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let safari = home.appendingPathComponent("Library/Safari", isDirectory: true)
        let bookmarks = safari.appendingPathComponent("Bookmarks.plist")
        if let handle = try? FileHandle(forReadingFrom: bookmarks) {
            try? handle.close()
            return true
        }
        // No bookmarks file yet: being able to list the folder is just as good a sign.
        return !FileManager.default.fileExists(atPath: bookmarks.path)
            && (try? FileManager.default.contentsOfDirectory(atPath: safari.path)) != nil
    }
}
