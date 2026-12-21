import Foundation

// Folders and multi-select. Every change that touches order or membership ends with `normalizeFolders()`, which
// is what keeps the folder overlay and the flat tab order agreeing.
extension TabStore {
    // MARK: Queries

    public func folder(_ id: UUID) -> TabFolder? { folders.first { $0.id == id } }

    /// A folder's tabs, in order.
    public func tabs(inFolder id: UUID) -> [BrowserTab] { orderedTabs.filter { $0.folderID == id } }

    /// One section's tabs and folders, ready to draw.
    public func listItems(pinned: Bool) -> [TabListItem] {
        let section = pinned ? pinnedTabs : regularTabs
        var folderOf: [UUID: UUID] = [:]
        for tab in section { if let folderID = tab.folderID { folderOf[tab.id] = folderID } }
        return TabFolder.items(for: section.map(\.id), folderOf: folderOf,
                               folders: folders.filter { $0.isPinned == pinned }, splits: splits)
    }

    /// False for a tab tucked away in a collapsed folder. The tab in front always shows (under its folder).
    public func isShownInList(_ tab: BrowserTab) -> Bool {
        guard let folderID = tab.folderID, folder(folderID)?.isCollapsed == true else { return true }
        return tab.id == selectedID
    }

    /// The tabs you can see in the list, in order. ⇧-click ranges run over these.
    public var visibleOrder: [UUID] { orderedTabs.filter(isShownInList).map(\.id) }

    // MARK: Multi-select

    /// ⌘-click.
    public func toggleMultiSelect(_ id: UUID) {
        guard tab(id) != nil else { return }
        multiSelection.toggle(id, current: selectedID)
    }

    /// ⇧-click.
    public func extendMultiSelect(to id: UUID) {
        guard tab(id) != nil else { return }
        multiSelection.extend(to: id, in: visibleOrder, current: selectedID)
    }

    public func clearMultiSelection() {
        if !multiSelection.isEmpty { multiSelection.clear() }
    }

    /// The picked tabs, in list order.
    public var multiSelectedIDs: [UUID] { multiSelection.ordered(in: orderedTabs.map(\.id)) }

    /// What a right-click or drag on `id` acts on: every picked tab when `id` is one of several picked,
    /// otherwise just `id`.
    public func actionTargets(for id: UUID) -> [UUID] {
        guard multiSelection.count > 1, multiSelection.contains(id) else { return [id] }
        return multiSelectedIDs
    }

    // MARK: Folders

    /// Makes a folder from `ids` where the first of them is. It's pinned when that tab is pinned (or as
    /// `pinned` says). With no tabs, an empty folder appears at the top of its section.
    @discardableResult
    public func createFolder(named name: String = TabFolder.defaultName, with ids: [UUID],
                             pinned: Bool? = nil) -> TabFolder {
        let members = orderedTabs.filter { ids.contains($0.id) }
        let folder = TabFolder(name: Self.cleanName(name) ?? TabFolder.defaultName,
                               isPinned: pinned ?? members.first?.isPinned ?? false)
        folders.append(folder)
        guard let first = members.first else { return folder }
        // Gather them at the first one's place, then let the folder claim them.
        var reordered = orderedTabs.filter { !ids.contains($0.id) || $0 === first }
        let index = reordered.firstIndex { $0 === first }!
        reordered.replaceSubrange(index...index, with: members)
        for tab in members {
            tab.folderID = folder.id
            tab.isPinned = folder.isPinned
        }
        tabs = reordered
        normalizeFolders()
        return folder
    }

    /// Puts tabs at the end of a folder (an empty folder's tabs go at the top of its section).
    public func addToFolder(_ ids: [UUID], folder folderID: UUID) {
        guard let folder = folder(folderID) else { return }
        let moving = Set(ids)
        let group = orderedTabs.filter { moving.contains($0.id) }
        guard !group.isEmpty else { return }
        var reordered = orderedTabs.filter { !moving.contains($0.id) }
        let index: Int
        if let last = reordered.lastIndex(where: { $0.folderID == folderID }) {
            index = last + 1
        } else if folder.isPinned {
            index = reordered.firstIndex { $0.isPinned } ?? 0
        } else {
            index = reordered.firstIndex { !$0.isPinned } ?? reordered.count
        }
        for tab in group {
            tab.folderID = folderID
            tab.isPinned = folder.isPinned
        }
        reordered.insert(contentsOf: group, at: index)
        tabs = reordered
        normalizeFolders()
    }

    /// Takes tabs out of their folders. They go just below the folder (or stay put if it's now empty).
    public func removeFromFolder(_ ids: [UUID]) {
        let moving = Set(ids)
        let group = orderedTabs.filter { moving.contains($0.id) && $0.folderID != nil }
        guard !group.isEmpty else { return }
        var reordered = orderedTabs
        for folderID in Set(group.compactMap(\.folderID)) {
            let leaving = group.filter { $0.folderID == folderID }
            let staying = reordered.filter { $0.folderID == folderID && !moving.contains($0.id) }
            leaving.forEach { $0.folderID = nil }
            guard let last = staying.last else { continue }
            reordered.removeAll { tab in leaving.contains { $0 === tab } }
            let index = reordered.firstIndex { $0 === last }! + 1
            reordered.insert(contentsOf: leaving, at: index)
        }
        tabs = reordered
        normalizeFolders()
    }

    /// Renames a folder. A blank name is ignored.
    public func renameFolder(_ id: UUID, to name: String) {
        guard let clean = Self.cleanName(name), let index = folders.firstIndex(where: { $0.id == id }),
              folders[index].name != clean else { return }
        folders[index].name = clean
    }

    public func setFolderCollapsed(_ id: UUID, _ collapsed: Bool) {
        guard let index = folders.firstIndex(where: { $0.id == id }), folders[index].isCollapsed != collapsed else { return }
        folders[index].isCollapsed = collapsed
        // A picked tab you can no longer see isn't picked.
        if collapsed { multiSelection.retain(Set(visibleOrder)) }
    }

    /// Moves a folder and its tabs to the end of the pinned section or the start of the regular one.
    public func setFolderPinned(_ id: UUID, _ pinned: Bool) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].isPinned = pinned
        let block = tabs(inFolder: id)
        var reordered = orderedTabs.filter { $0.folderID != id }
        block.forEach { $0.isPinned = pinned }
        let at = reordered.firstIndex { !$0.isPinned } ?? reordered.count
        reordered.insert(contentsOf: block, at: at)
        tabs = reordered
        normalizeFolders()
    }

    /// Removes a folder. Its tabs stay where they are, out of the folder; returns them so the caller can close
    /// them instead when that's what you picked.
    @discardableResult
    public func deleteFolder(_ id: UUID) -> [UUID] {
        guard folders.contains(where: { $0.id == id }) else { return [] }
        let members = tabs(inFolder: id)
        members.forEach { $0.folderID = nil }
        folders.removeAll { $0.id == id }
        return members.map(\.id)
    }

    /// Drags a folder (with its tabs) to a tab's place, before it when moving up and after it when moving down.
    /// A tab in another folder stands for that whole folder: folders don't nest.
    public func moveFolder(_ id: UUID, to target: UUID) {
        guard let targetTab = tab(target), targetTab.folderID != id else { return }
        let anchorBlock = targetTab.folderID.map { tabs(inFolder: $0) } ?? [targetTab]
        moveFolder(id, besides: anchorBlock, pinned: targetTab.isPinned)
    }

    /// Drags a folder to another folder's place.
    public func moveFolder(_ id: UUID, toFolder other: UUID) {
        guard id != other, let target = folder(other) else { return }
        let block = tabs(inFolder: other)
        if block.isEmpty {
            // An empty folder has no place in the tab order; just follow it into its section.
            if folder(id)?.isPinned != target.isPinned { setFolderPinned(id, target.isPinned) }
            if let from = folders.firstIndex(where: { $0.id == id }), let to = folders.firstIndex(where: { $0.id == other }) {
                let moving = folders.remove(at: from)
                let at = folders.firstIndex { $0.id == other }!
                folders.insert(moving, at: from < to ? at + 1 : at)
            }
            return
        }
        moveFolder(id, besides: block, pinned: target.isPinned)
    }

    private func moveFolder(_ id: UUID, besides anchor: [BrowserTab], pinned: Bool) {
        guard let index = folders.firstIndex(where: { $0.id == id }), let anchorFirst = anchor.first else { return }
        let block = tabs(inFolder: id)
        folders[index].isPinned = pinned
        guard let blockFirst = block.first else {
            normalizeFolders()
            return
        }
        let visual = orderedTabs
        let movingDown = visual.firstIndex { $0 === blockFirst }! < visual.firstIndex { $0 === anchorFirst }!
        var reordered = visual.filter { $0.folderID != id }
        let at = movingDown ? reordered.firstIndex { $0 === anchor.last! }! + 1 : reordered.firstIndex { $0 === anchorFirst }!
        block.forEach { $0.isPinned = pinned }
        reordered.insert(contentsOf: block, at: at)
        tabs = reordered
        normalizeFolders()
    }

    // MARK: Keeping things in step

    /// Fixes up the folder overlay after any change: tabs pointing at a folder that's gone leave it, a folder's
    /// tabs share its pinned state, and they sit together where the first of them is. Pinned tabs come first.
    public func normalizeFolders() {
        // No folders: nothing to do, and the order stays exactly as it was before folders existed.
        if folders.isEmpty, !tabs.contains(where: { $0.folderID != nil }) { return }
        let byID = Dictionary(folders.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for tab in tabs {
            guard let folderID = tab.folderID else { continue }
            if let folder = byID[folderID] {
                if tab.isPinned != folder.isPinned { tab.isPinned = folder.isPinned }
            } else {
                tab.folderID = nil
            }
        }
        let visual = orderedTabs
        var result: [BrowserTab] = []
        result.reserveCapacity(visual.count)
        var placed = Set<UUID>()
        for tab in visual {
            if let folderID = tab.folderID {
                guard placed.insert(folderID).inserted else { continue }
                result += visual.filter { $0.folderID == folderID }
            } else {
                result.append(tab)
            }
        }
        if !result.elementsEqual(tabs, by: ===) { tabs = result }
    }

    static func cleanName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(60))
    }
}
