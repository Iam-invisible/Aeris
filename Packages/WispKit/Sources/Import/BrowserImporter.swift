import Foundation

/// Reads the chosen kinds of data from one profile of a detected browser.
///
/// Everything runs in a detached task, off the main actor. Other browsers' files are only ever read: SQLite
/// databases are copied to a temporary folder first (see `SQLiteSnapshot`). Missing files just mean "nothing
/// to import". If one kind can't be read, the others are still returned; the call only throws when every
/// requested kind failed, or when macOS needs Full Disk Access first.
public enum BrowserImporter {
    /// History is capped to the most recent pages, which keeps the import (and Wisp's database) small.
    public static let historyLimit = 50_000

    /// Reads the chosen kinds from one profile. Runs off the main actor; never writes to the other browser's files.
    public static func read(_ browser: DetectedBrowser, profile: BrowserProfile, kinds: Set<ImportKind>) async throws -> ImportedData {
        try await Task.detached(priority: .userInitiated) {
            try readNow(browser, profile: profile, kinds: kinds)
        }.value
    }

    static func readNow(_ browser: DetectedBrowser, profile: BrowserProfile, kinds: Set<ImportKind>,
                        historyLimit: Int = historyLimit) throws -> ImportedData {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        if !fm.fileExists(atPath: profile.folder.path, isDirectory: &isDirectory) || !isDirectory.boolValue {
            // A folder macOS hides from Wisp looks missing too; that one needs Full Disk Access, not a re-scan.
            if browser.needsFullDiskAccess { throw ImportError.needsFullDiskAccess(browser: browser.name) }
            throw ImportError.profileNotFound(browser: browser.name)
        }

        var data = ImportedData()
        var failures: [ImportError] = []
        for kind in ImportKind.allCases where kinds.contains(kind) && browser.kinds.contains(kind) {
            do {
                try read(kind, browser: browser, profile: profile, historyLimit: historyLimit, into: &data)
            } catch ImportError.needsFullDiskAccess(let name) {
                throw ImportError.needsFullDiskAccess(browser: name)
            } catch where ImportError.isPermissionDenied(error) {
                throw ImportError.needsFullDiskAccess(browser: browser.name)
            } catch {
                failures.append(.unreadable(browser: browser.name, kind: kind))
            }
        }
        let attempted = kinds.intersection(browser.kinds).count
        if let first = failures.first, failures.count == attempted { throw first }
        return data
    }

    private static func read(_ kind: ImportKind, browser: DetectedBrowser, profile: BrowserProfile,
                             historyLimit: Int, into data: inout ImportedData) throws {
        let folder = profile.folder
        switch (browser.family, kind) {
        case (.chromium, .bookmarks), (.arc, .bookmarks):
            if let file = try contents(folder.appendingPathComponent("Bookmarks")) {
                data.bookmarks += try ChromiumBookmarksReader.read(file)
            }
            if browser.family == .arc, let sidebar = try arcSidebar(profile) {
                data.bookmarks = sidebar.favorites + data.bookmarks
            }
        case (.chromium, .history), (.arc, .history):
            data.history = try ChromiumHistoryReader.read(folder.appendingPathComponent("History"), limit: historyLimit)
        case (.chromium, .extensions), (.arc, .extensions):
            data.extensions = ChromiumExtensionsReader.read(profile: folder)
        case (.chromium, .tabs):
            data.tabGroups = ChromiumSessionReader.read(profile: folder)
        case (.arc, .tabs):
            data.tabGroups = try arcSidebar(profile)?.spaces ?? []

        case (.firefox, .bookmarks):
            data.bookmarks = try FirefoxPlacesReader.bookmarks(folder.appendingPathComponent("places.sqlite"))
        case (.firefox, .history):
            data.history = try FirefoxPlacesReader.history(folder.appendingPathComponent("places.sqlite"), limit: historyLimit)

        case (.safari, .bookmarks):
            if let file = try contents(folder.appendingPathComponent("Bookmarks.plist")) {
                data.bookmarks = try SafariBookmarksReader.read(file)
            } else if !FullDiskAccess.isGranted(home: folder.deletingLastPathComponent().deletingLastPathComponent()) {
                throw ImportError.needsFullDiskAccess(browser: browser.name)
            }
        case (.safari, .history):
            data.history = try SafariHistoryReader.read(folder.appendingPathComponent("History.db"), limit: historyLimit)

        case (.orion, .bookmarks):
            if let file = try contents(folder.appendingPathComponent("favourites.plist")) {
                data.bookmarks = try OrionReader.bookmarks(file)
            }
        case (.orion, .history):
            data.history = try OrionReader.history(folder.appendingPathComponent("history"), limit: historyLimit)

        case (.firefox, .tabs), (.firefox, .extensions), (.safari, .tabs), (.safari, .extensions),
             (.orion, .tabs), (.orion, .extensions):
            return
        }
    }

    /// Arc keeps `StorableSidebar.json` in its app support folder, two levels above `User Data/<profile>`.
    private static func arcSidebar(_ profile: BrowserProfile) throws -> ArcSidebarReader.Result? {
        let arcFolder = profile.folder.deletingLastPathComponent().deletingLastPathComponent()
        guard let file = try contents(arcFolder.appendingPathComponent("StorableSidebar.json")) else { return nil }
        return try ArcSidebarReader.read(file, profileFolder: profile.folder.lastPathComponent)
    }

    /// The file's bytes, or nil when it doesn't exist. Permission errors are thrown (they mean Full Disk Access).
    private static func contents(_ file: URL) throws -> Data? {
        do {
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        } catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT) {
            return nil
        }
    }
}
