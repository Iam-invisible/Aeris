import Foundation

// Tidy Tabs: turning the on-device model's topic groups into folders.
extension TabStore {
    /// A group needs at least this many tabs to become a folder; a folder of one tab isn't tidier.
    public static let minTidyFolderSize = 2

    /// Sorts this Space's loose regular tabs into folders, one per group, named after it. Tabs already in a
    /// folder you made stay where they are; a group with the same name as one of your regular folders joins it.
    /// "Other" and one-tab groups stay loose, below the folders. Split tabs go together, into the folder the
    /// first of them was grouped in. With `collapse`, the folders close, except the one holding the tab in front.
    /// Returns the folders it filled, in group order.
    @discardableResult
    public func sortIntoFolders(_ groups: [TidyGroup], collapse: Bool = true) -> [UUID] {
        let loose = Set(regularTabs.filter { $0.folderID == nil }.map(\.id))
        var used = Set<UUID>()
        var filled: [UUID] = []
        var members: [UUID: [UUID]] = [:]
        var leftovers: [UUID] = []

        for group in groups {
            var ids: [UUID] = []
            for id in group.tabIDs where loose.contains(id) && used.insert(id).inserted {
                ids.append(id)
                if let partner = split(containing: id)?.partner(of: id), loose.contains(partner),
                   used.insert(partner).inserted {
                    ids.append(partner)
                }
            }
            let isOther = group.name.lowercased() == TidyPlan.otherGroupName.lowercased()
            guard !isOther, ids.count >= Self.minTidyFolderSize, let name = Self.cleanName(group.name) else {
                leftovers += ids
                continue
            }
            let folderID: UUID
            if let existing = folders.first(where: { !$0.isPinned && $0.name.lowercased() == name.lowercased() }) {
                folderID = existing.id
                if members[folderID] == nil { members[folderID] = tabs(inFolder: folderID).map(\.id) }
            } else {
                let folder = TabFolder(name: name, isPinned: false)
                folders.append(folder)
                folderID = folder.id
            }
            if !filled.contains(folderID) { filled.append(folderID) }
            members[folderID, default: []] += ids
            for id in ids { tab(id)?.folderID = folderID }
        }
        guard !filled.isEmpty else { return [] }

        // Filled folders first, then your other folders, then loose tabs (the plan's, then any it left out).
        var order = filled.flatMap { members[$0] ?? [] }
        let filledSet = Set(filled)
        order += regularTabs.filter { $0.folderID.map { !filledSet.contains($0) } ?? false }.map(\.id)
        order += leftovers
        arrange(regular: order)

        if collapse {
            for id in filled where !tabs(inFolder: id).contains(where: { $0.id == selectedID }) {
                setFolderCollapsed(id, true)
            }
        }
        return filled
    }
}
