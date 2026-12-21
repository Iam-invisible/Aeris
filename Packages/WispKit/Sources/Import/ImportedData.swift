import Foundation

/// What can be brought over from another browser. Each source offers some of these (`DetectedBrowser.kinds`).
public enum ImportKind: String, CaseIterable, Sendable, Identifiable, Codable {
    case bookmarks, history, tabs, extensions

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bookmarks: "Bookmarks"
        case .history: "History"
        case .tabs: "Open tabs"
        case .extensions: "Extensions"
        }
    }
}

/// A bookmark from another browser, with the folders it was in ("Bookmarks Bar" ▸ "Work").
public struct ImportedBookmark: Sendable, Equatable {
    public var title: String
    public var url: URL
    /// Folder names from the top. Empty for bookmarks at the top level. The browser's own root folders
    /// ("Bookmarks Bar", "Other Bookmarks", "Menu") are left out, so most bookmarks start at their real folder.
    public var folder: [String]
    /// Arc's favorites and Safari's Favorites bar become Wisp favorites.
    public var isFavorite: Bool

    public init(title: String, url: URL, folder: [String] = [], isFavorite: Bool = false) {
        self.title = title
        self.url = url
        self.folder = folder
        self.isFavorite = isFavorite
    }
}

/// One page from another browser's history, with its visit counts merged.
public struct ImportedVisit: Sendable, Equatable {
    public var url: URL
    public var title: String
    public var visitCount: Int
    public var typedCount: Int
    public var lastVisit: Date

    public init(url: URL, title: String, visitCount: Int, typedCount: Int = 0, lastVisit: Date) {
        self.url = url
        self.title = title
        self.visitCount = visitCount
        self.typedCount = typedCount
        self.lastVisit = lastVisit
    }
}

/// An open tab from another browser.
public struct ImportedTab: Sendable, Equatable {
    public var url: URL
    public var title: String
    public var isPinned: Bool

    public init(url: URL, title: String, isPinned: Bool = false) {
        self.url = url
        self.title = title
        self.isPinned = isPinned
    }
}

/// Tabs that belong together: one window of a Chrome-family browser, or one of Arc's Spaces.
public struct ImportedTabGroup: Sendable, Equatable {
    /// The Space's name (Arc), or nil for a plain window.
    public var name: String?
    /// An emoji or short text Arc shows as the Space's icon, if any.
    public var emoji: String?
    public var tabs: [ImportedTab]

    public init(name: String? = nil, emoji: String? = nil, tabs: [ImportedTab]) {
        self.name = name
        self.emoji = emoji
        self.tabs = tabs
    }
}

/// A Chrome Web Store extension installed in another browser (only store extensions; Wisp reinstalls them
/// from the store, so nothing is copied from the other browser's folders).
public struct ImportedExtension: Sendable, Equatable, Identifiable {
    /// The Chrome Web Store id (32 letters a–p).
    public var id: String
    public var name: String
    public var isEnabled: Bool

    public init(id: String, name: String, isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
    }
}

/// Everything read from one browser profile.
public struct ImportedData: Sendable, Equatable {
    public var bookmarks: [ImportedBookmark] = []
    public var history: [ImportedVisit] = []
    public var tabGroups: [ImportedTabGroup] = []
    public var extensions: [ImportedExtension] = []

    public init(bookmarks: [ImportedBookmark] = [], history: [ImportedVisit] = [],
                tabGroups: [ImportedTabGroup] = [], extensions: [ImportedExtension] = []) {
        self.bookmarks = bookmarks
        self.history = history
        self.tabGroups = tabGroups
        self.extensions = extensions
    }
}

/// Which engine family a browser's files come from (decides which readers apply).
public enum BrowserFamily: String, Sendable, Equatable, Codable {
    /// Chrome, Brave, Edge, Vivaldi, Opera, Dia, Comet, Chromium… (Arc is its own family for tabs.)
    case chromium
    /// Arc: Chromium files for bookmarks, history and extensions, plus `StorableSidebar.json` for Spaces and tabs.
    case arc
    /// Firefox and Zen: `places.sqlite`.
    case firefox
    /// Safari: `~/Library/Safari` (needs Full Disk Access).
    case safari
    /// Orion (Kagi).
    case orion
}

/// One profile of an installed browser that has something to import.
public struct BrowserProfile: Sendable, Equatable, Identifiable, Hashable {
    /// Stable within a run: the profile folder's path.
    public var id: String { folder.path }
    /// The profile's name as the browser shows it ("Person 1", "Work"), or "Default".
    public var name: String
    public var folder: URL

    public init(name: String, folder: URL) {
        self.name = name
        self.folder = folder
    }
}

/// An installed browser Wisp can import from.
public struct DetectedBrowser: Sendable, Equatable, Identifiable {
    /// Short stable key ("chrome", "brave", "arc", "safari"…).
    public var id: String
    public var name: String
    /// For the app icon (`NSWorkspace.urlForApplication(withBundleIdentifier:)`), when known.
    public var bundleIdentifier: String?
    public var family: BrowserFamily
    public var profiles: [BrowserProfile]
    /// What this browser can give us.
    public var kinds: [ImportKind]
    /// True when macOS blocks reading its files until Wisp has Full Disk Access (Safari).
    public var needsFullDiskAccess: Bool

    public init(id: String, name: String, bundleIdentifier: String?, family: BrowserFamily,
                profiles: [BrowserProfile], kinds: [ImportKind], needsFullDiskAccess: Bool = false) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.family = family
        self.profiles = profiles
        self.kinds = kinds
        self.needsFullDiskAccess = needsFullDiskAccess
    }
}
