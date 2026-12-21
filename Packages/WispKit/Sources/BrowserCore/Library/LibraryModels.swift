import Foundation

/// One page in history (one row per unique URL, with visit counts for ranking).
public struct HistoryEntry: Sendable, Equatable, Identifiable, Hashable {
    public var id: Int64
    public var url: URL
    public var title: String
    public var visitCount: Int
    public var typedCount: Int
    public var lastVisit: Date

    public init(id: Int64, url: URL, title: String, visitCount: Int, typedCount: Int, lastVisit: Date) {
        self.id = id
        self.url = url
        self.title = title
        self.visitCount = visitCount
        self.typedCount = typedCount
        self.lastVisit = lastVisit
    }

    /// Title, or the host if the page never reported one.
    public var displayTitle: String {
        title.isEmpty ? (url.host() ?? url.absoluteString) : title
    }
}

/// A saved page. Favorites are bookmarks shown as the icon grid at the top of the sidebar.
public struct Bookmark: Sendable, Equatable, Identifiable, Hashable {
    public var id: Int64
    public var url: URL
    public var title: String
    public var isFavorite: Bool
    /// Sort order; fractional so items can be moved between neighbours without renumbering.
    public var position: Double
    public var created: Date
    /// Folder names from the top ("Work" ▸ "Docs"); empty at the top level. Imported bookmarks keep theirs.
    public var folder: [String]

    public init(id: Int64, url: URL, title: String, isFavorite: Bool, position: Double, created: Date,
                folder: [String] = []) {
        self.id = id
        self.url = url
        self.title = title
        self.isFavorite = isFavorite
        self.position = position
        self.created = created
        self.folder = folder
    }

    public var displayTitle: String {
        title.isEmpty ? (url.host() ?? url.absoluteString) : title
    }
}
