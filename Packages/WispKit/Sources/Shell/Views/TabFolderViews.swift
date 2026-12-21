import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// A tab folder's row in the sidebar: folder icon, name (edited in place), a count while collapsed, and a
/// chevron that turns as it opens. Click opens or closes it; tabs dropped on it go inside.
struct FolderRow: View {
    let folder: TabFolder
    let count: Int
    let isDropTarget: Bool
    let isRenaming: Bool
    let model: BrowserWindowModel
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 9) {
            WispIconView(.folder, size: 16)
                .frame(width: 16, height: 16)
                .foregroundStyle(.secondary)
            if isRenaming {
                FolderNameField(folder: folder, model: model, size: 13)
            } else {
                Text(folder.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 2)
            if folder.isCollapsed, count > 0 {
                Text("\(count)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            WispIconView(.disclosure, size: 11, weight: 1.2)
                .rotationEffect(.degrees(folder.isCollapsed ? 0 : 90))
                .foregroundStyle(.tertiary)
                .opacity(hovering || folder.isCollapsed ? 1 : 0.5)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background { FolderHighlight(isDropTarget: isDropTarget, hovering: hovering, cornerRadius: 8) }
        .contentShape(Rectangle())
        .onTapGesture { if !isRenaming { model.toggleFolder(folder.id) } }
        .onHover { hovering = $0 }
        .wispContextMenu { FolderContextMenu(folder: folder, model: model) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Folder, \(folder.name)")
        .accessibilityValue(folder.isCollapsed ? "Collapsed, \(count) tabs" : "Expanded")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.toggleFolder(folder.id) }
    }
}

/// A folder in the compact tab bar: one chip that opens the folder's tabs beside it, or tucks them away.
struct CompactFolderChip: View {
    let folder: TabFolder
    let count: Int
    let isDropTarget: Bool
    let isRenaming: Bool
    let model: BrowserWindowModel
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            WispIconView(.folder, size: 14)
                .foregroundStyle(.secondary)
            if isRenaming {
                FolderNameField(folder: folder, model: model, size: 12).frame(width: 110)
            } else {
                Text(folder.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
            }
            if folder.isCollapsed, count > 0 {
                Text("\(count)").font(.system(size: 10).monospacedDigit()).foregroundStyle(.tertiary)
            }
            WispIconView(.disclosure, size: 10, weight: 1.2)
                .rotationEffect(.degrees(folder.isCollapsed ? 0 : 180))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background { FolderHighlight(isDropTarget: isDropTarget, hovering: hovering, cornerRadius: 8) }
        .contentShape(Rectangle())
        .onTapGesture { if !isRenaming { model.toggleFolder(folder.id) } }
        .onHover { hovering = $0 }
        .wispContextMenu { FolderContextMenu(folder: folder, model: model) }
        .wispHelp(folder.name)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Folder, \(folder.name)")
        .accessibilityValue(folder.isCollapsed ? "Collapsed, \(count) tabs" : "Expanded")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.toggleFolder(folder.id) }
    }
}

/// The hover and "drop here" look shared by folder rows and chips.
private struct FolderHighlight: View {
    let isDropTarget: Bool
    let hovering: Bool
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(Color.primary.opacity(isDropTarget ? 0.09 : hovering ? 0.045 : 0))
            .overlay {
                if isDropTarget { shape.strokeBorder(Color.primary.opacity(0.22), lineWidth: 1) }
            }
    }
}

/// Edits a folder's name in place. Return or clicking away saves; Escape keeps the old name.
struct FolderNameField: View {
    let folder: TabFolder
    let model: BrowserWindowModel
    let size: CGFloat
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Folder name", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: size, weight: .medium))
            .focused($focused)
            .onAppear {
                text = folder.name
                // Focus once the field is in the window, or the request is dropped.
                DispatchQueue.main.async { focused = true }
            }
            .onSubmit(commit)
            .onExitCommand { model.renamingFolderID = nil }
            .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
            .accessibilityLabel("Folder name")
    }

    private func commit() {
        guard model.renamingFolderID == folder.id else { return }
        model.renameFolder(folder.id, to: text)
    }
}

/// Right-click on a folder.
struct FolderContextMenu: View {
    let folder: TabFolder
    let model: BrowserWindowModel

    var body: some View {
        Button("Rename Folder") { model.renamingFolderID = folder.id }
        Button(folder.isCollapsed ? "Expand Folder" : "Collapse Folder") { model.toggleFolder(folder.id) }
        Button(folder.isPinned ? "Unpin Folder" : "Pin Folder") { model.setFolderPinned(folder.id, !folder.isPinned) }
        WispMenuDivider()
        let count = model.store.tabs(inFolder: folder.id).count
        Button("Delete Folder, Keep Tabs") { model.deleteFolder(folder.id, closingTabs: false) }
        Button(count == 1 ? "Delete Folder and Its Tab" : "Delete Folder and Its \(count) Tabs") {
            model.deleteFolder(folder.id, closingTabs: true)
        }
        .disabled(count == 0)
    }
}

/// "Add to Folder" (with "New Folder" first) and "Remove from Folder", for one tab or several.
struct AddToFolderMenu: View {
    let ids: [UUID]
    let model: BrowserWindowModel

    var body: some View {
        let store = model.store
        let tabFolders = Set(ids.compactMap { store.tab($0)?.folderID })
        WispSubmenu("Add to Folder") {
            Button("New Folder") { model.newFolder(with: ids) }
            let folders = store.folders
            if !folders.isEmpty { WispMenuDivider() }
            ForEach(folders) { folder in
                Button(folder.name) { model.addTabs(ids, toFolder: folder.id) }
                    .disabled(ids.allSatisfy { store.tab($0)?.folderID == folder.id })
            }
        }
        if !tabFolders.isEmpty {
            Button("Remove from Folder") { model.removeFromFolder(ids) }
        }
    }
}

/// Right-click on one of several picked tabs: every action applies to all of them.
struct MultiTabContextMenu: View {
    let ids: [UUID]
    let model: BrowserWindowModel

    var body: some View {
        let tabs = ids.compactMap(model.store.tab)
        let count = tabs.count
        Button("Copy as list") { model.copyTabs(ids, markdown: false) }
        Button("Copy as Markdown") { model.copyTabs(ids, markdown: true) }
        WispMenuDivider()
        let allPinned = tabs.allSatisfy(\.isPinned)
        Button(allPinned ? "Unpin \(count) Tabs" : "Pin \(count) Tabs") { model.setPinned(ids, !allPinned) }
        if model.isEnabled(.media) {
            let allMuted = tabs.allSatisfy(\.isMuted)
            Button(allMuted ? "Unmute \(count) Tabs" : "Mute \(count) Tabs") { model.toggleMute(ids) }
        }
        WispMenuDivider()
        AddToFolderMenu(ids: ids, model: model)
        let others = model.spaces.filter { $0.id != model.spaceID }
        if !others.isEmpty {
            WispSubmenu("Move to Space") {
                ForEach(others) { space in
                    Button { model.moveTabs(ids, toSpace: space.id) } label: {
                        Label(space.name, systemImage: SpaceIconView.menuSymbol(for: space.icon))
                    }
                }
            }
        }
        WispMenuDivider()
        if !model.isPrivate {
            Button("Archive \(count) Tabs") { model.archiveSelectedTabs(ids) }
        }
        Button("Close \(count) Tabs") { model.closeTabs(ids) }
    }
}

// MARK: - Dragging folders

extension View {
    /// Lets a folder's row be dragged to reorder it (its tabs come along).
    func folderDragSource(_ folder: TabFolder, model: BrowserWindowModel) -> some View {
        onDrag {
            model.beginDrag(folder: folder.id)
            return NSItemProvider(object: folder.name as NSString)
        }
    }

    /// Tabs dropped on a folder's row go into it; a folder dragged over it takes its place.
    func folderDropTarget(_ folder: TabFolder, model: BrowserWindowModel) -> some View {
        onDrop(of: [.url, .plainText], delegate: FolderRowDrop(folder: folder.id, model: model))
    }
}

private struct FolderRowDrop: DropDelegate {
    let folder: UUID
    let model: BrowserWindowModel

    func validateDrop(info: DropInfo) -> Bool { model.draggingTabID != nil || model.draggingFolderID != nil }

    func dropEntered(info: DropInfo) {
        if model.draggingFolderID != nil {
            model.moveDraggedFolder(ontoFolder: folder)
        } else if let dragged = model.draggingTabID, model.store.tab(dragged)?.folderID != folder {
            withMotion(model.motion) { model.folderDropTargetID = folder }
        }
    }

    func dropExited(info: DropInfo) {
        if model.folderDropTargetID == folder { withMotion(model.motion) { model.folderDropTargetID = nil } }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        model.dropDragged(onFolder: folder)
        model.endDrag()
        return true
    }
}
