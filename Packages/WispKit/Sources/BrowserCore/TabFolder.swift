import Foundation

/// A named group of tabs in the tab list (Arc-style folders), pinned or regular.
///
/// Why it's a light overlay instead of a tree: everything else (⌘1…⌘9, Control-Tab, tab sleep, the compact bar)
/// works on the flat tab order. A tab says which folder it's in (`BrowserTab.folderID`), and `TabStore` keeps a
/// folder's tabs next to each other in that order, so the folder shows where its first tab is.
public struct TabFolder: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var isPinned: Bool
    public var isCollapsed: Bool

    /// The name a new folder gets before you type one.
    public static let defaultName = "New folder"

    public init(id: UUID = UUID(), name: String = TabFolder.defaultName, isPinned: Bool = false,
                isCollapsed: Bool = false) {
        self.id = id
        self.name = name
        self.isPinned = isPinned
        self.isCollapsed = isCollapsed
    }
}

/// One item in a tab list section: a tab (or split pair) on its own, or a folder with its tabs.
public enum TabListItem: Hashable, Sendable, Identifiable {
    case entry(TabListEntry)
    case folder(TabFolder, children: [TabListEntry])

    public var id: UUID {
        switch self {
        case .entry(let entry): entry.id
        case .folder(let folder, _): folder.id
        }
    }
}

extension TabFolder {
    /// Groups one section's tabs for display. A folder shows where its first tab is; folders with no tabs in
    /// `ids` come first (an empty folder has no place of its own in the tab order). Split pairs join as usual,
    /// inside a folder only when both tabs are in it.
    /// - Parameters:
    ///   - ids: the section's tabs in order.
    ///   - folderOf: each tab's folder, for tabs in one.
    ///   - folders: this section's folders.
    public static func items(for ids: [UUID], folderOf: [UUID: UUID], folders: [TabFolder],
                             splits: [TabSplit]) -> [TabListItem] {
        let byID = Dictionary(folders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func folderOfTab(_ id: UUID) -> UUID? { folderOf[id].flatMap { byID[$0] != nil ? $0 : nil } }

        let used = Set(ids.compactMap(folderOfTab))
        var result: [TabListItem] = folders.filter { !used.contains($0.id) }.map { .folder($0, children: []) }

        // Loose tabs are grouped once, over the whole section, so a pair split apart by a folder still joins.
        let loose = ids.filter { folderOfTab($0) == nil }
        var entryAt: [UUID: TabListEntry] = [:]
        for entry in TabSplit.entries(for: loose, splits: splits) {
            switch entry {
            case .single(let id): entryAt[id] = entry
            case .pair(let split):
                if let first = loose.first(where: split.contains) { entryAt[first] = entry }
            }
        }

        var shownFolders = Set<UUID>()
        for id in ids {
            if let folderID = folderOfTab(id) {
                guard shownFolders.insert(folderID).inserted, let folder = byID[folderID] else { continue }
                let members = ids.filter { folderOfTab($0) == folderID }
                result.append(.folder(folder, children: TabSplit.entries(for: members, splits: splits)))
            } else if let entry = entryAt[id] {
                result.append(.entry(entry))
            }
        }
        return result
    }
}
