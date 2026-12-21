import AppKit
import BrowserCore
import DesignSystem
import Foundation
import SwiftUI

/// Tab multi-select and tab folders: what clicks, menus and drops in the tab list call. The rules (ranges,
/// moving several tabs, keeping a folder's tabs together) are in BrowserCore's `TabStore`; this adds motion,
/// web view clean-up and saving.
extension BrowserWindowModel {
    // MARK: Clicks

    /// A click on a tab row or chip: ⌘ picks or unpicks it, ⇧ picks a range, a plain click shows it and
    /// clears the picks.
    func clickTab(_ id: UUID, modifiers: NSEvent.ModifierFlags = NSEvent.modifierFlags) {
        if modifiers.contains(.command) {
            withMotion(motion) { store.toggleMultiSelect(id) }
        } else if modifiers.contains(.shift) {
            withMotion(motion) { store.extendMultiSelect(to: id) }
        } else {
            clearTabMultiSelection()
            select(id)
        }
    }

    func clearTabMultiSelection() {
        guard !store.multiSelection.isEmpty else { return }
        withMotion(motion) { store.clearMultiSelection() }
    }

    /// True while `id` is one of several picked tabs (it gets the picked highlight).
    func isMultiSelected(_ id: UUID) -> Bool {
        store.multiSelection.count > 1 && store.multiSelection.contains(id)
    }

    /// The tabs a drag is carrying, so their rows can dim together.
    var draggedTabIDs: Set<UUID> {
        guard let dragged = draggingTabID else { return [] }
        return Set(store.actionTargets(for: dragged))
    }

    // MARK: Actions on several tabs

    func closeTabs(_ ids: [UUID]) {
        clearTabMultiSelection()
        for id in ids { close(id) }
    }

    func setPinned(_ ids: [UUID], _ pinned: Bool) {
        clearTabMultiSelection()
        withMotion(motion) { store.moveToSection(ids.filter { store.tab($0)?.isPinned != pinned }, pinned: pinned) }
        sessionChanged()
    }

    /// Mutes them all, or unmutes them all when every one is already muted.
    func toggleMute(_ ids: [UUID]) {
        let tabs = ids.compactMap(store.tab)
        let mute = tabs.contains { !$0.isMuted }
        for tab in tabs where tab.isMuted != mute { toggleMute(tab) }
        clearTabMultiSelection()
    }

    func moveTabs(_ ids: [UUID], toSpace space: UUID) {
        clearTabMultiSelection()
        for id in ids { moveTab(id, toSpace: space) }
    }

    func archiveSelectedTabs(_ ids: [UUID]) {
        clearTabMultiSelection()
        archiveTabs(ids)
    }

    // MARK: Folders

    /// Makes a folder holding `ids` and starts editing its name.
    func newFolder(with ids: [UUID]) {
        clearTabMultiSelection()
        let folder = withMotion(motion) { store.createFolder(with: ids) }
        renamingFolderID = folder.id
        sessionChanged()
    }

    /// File ▸ New Tab Folder: a folder holding the picked tabs, or the tab in front.
    func newFolderFromMenu() {
        let ids = store.multiSelection.count > 1 ? store.multiSelectedIDs : store.selectedID.map { [$0] } ?? []
        newFolder(with: ids)
    }

    func addTabs(_ ids: [UUID], toFolder folder: UUID) {
        clearTabMultiSelection()
        withMotion(motion) {
            store.addToFolder(ids, folder: folder)
            store.setFolderCollapsed(folder, false)
        }
        sessionChanged()
    }

    func removeFromFolder(_ ids: [UUID]) {
        clearTabMultiSelection()
        withMotion(motion) { store.removeFromFolder(ids) }
        sessionChanged()
    }

    func renameFolder(_ id: UUID, to name: String) {
        store.renameFolder(id, to: name)
        renamingFolderID = nil
        sessionChanged()
    }

    func toggleFolder(_ id: UUID) {
        guard let folder = store.folder(id) else { return }
        withMotion(motion) { store.setFolderCollapsed(id, !folder.isCollapsed) }
        sessionChanged()
    }

    func setFolderPinned(_ id: UUID, _ pinned: Bool) {
        withMotion(motion) { store.setFolderPinned(id, pinned) }
        sessionChanged()
    }

    /// Deletes a folder, keeping its tabs (out of the folder, where they were) or closing them.
    func deleteFolder(_ id: UUID, closingTabs: Bool) {
        if renamingFolderID == id { renamingFolderID = nil }
        let members = withMotion(motion) { store.deleteFolder(id) }
        if closingTabs { closeTabs(members) }
        sessionChanged()
    }

    // MARK: Dropping on a folder

    /// A dragged tab (or picked tabs) dropped on a folder's row goes in at the end. A dragged folder takes the
    /// other folder's place.
    func dropDragged(onFolder id: UUID) {
        if let folder = draggingFolderID {
            if folder != id {
                withMotion(motion) { store.moveFolder(folder, toFolder: id) }
                sessionChanged()
            }
        } else if let dragged = draggingTabID {
            let ids = store.actionTargets(for: dragged)
            if !ids.allSatisfy({ store.tab($0)?.folderID == id }) { addTabs(ids, toFolder: id) }
        }
        folderDropTargetID = nil
    }

    /// While a folder is dragged over another folder, it moves there live (like tabs do).
    func moveDraggedFolder(ontoFolder id: UUID) {
        guard let folder = draggingFolderID, folder != id else { return }
        withMotion(motion) { store.moveFolder(folder, toFolder: id) }
        sessionChanged()
    }
}
