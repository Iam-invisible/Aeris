import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// Drag-to-reorder for tab rows and chips. Rows move live as the drag passes over them (like Arc),
/// so dropping only has to finish the gesture. The dragged item carries the page URL, which lets a
/// tab be dropped on the favorites grid or into another app.
extension View {
    func tabDragSource(_ tab: BrowserTab, model: BrowserWindowModel) -> some View {
        modifier(HoverPreview(model: model, tab: tab)).onDrag {
            model.beginDrag(tab: tab.id)
            if let url = tab.url { return NSItemProvider(object: url as NSURL) }
            return NSItemProvider(object: tab.displayTitle as NSString)
        }
    }

    func tabDropTarget(_ tab: BrowserTab, model: BrowserWindowModel) -> some View {
        onDrop(of: [.url, .plainText], delegate: TabRowDrop(target: tab.id, model: model))
    }

    /// A drop zone that moves the dragged tab into (or out of) the pinned section.
    func tabSectionDropTarget(pinned: Bool, model: BrowserWindowModel) -> some View {
        onDrop(of: [.url, .plainText], delegate: TabSectionDrop(pinned: pinned, model: model))
    }
}

private struct TabRowDrop: DropDelegate {
    let target: UUID
    let model: BrowserWindowModel

    func validateDrop(info: DropInfo) -> Bool { model.draggingTabID != nil || model.draggingFolderID != nil }

    func dropEntered(info: DropInfo) {
        model.moveDraggedTab(onto: target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        model.endDrag()
        return true
    }
}

private struct TabSectionDrop: DropDelegate {
    let pinned: Bool
    let model: BrowserWindowModel

    func validateDrop(info: DropInfo) -> Bool { model.draggingTabID != nil || model.draggingFolderID != nil }

    func dropEntered(info: DropInfo) {
        if let folder = model.draggingFolderID {
            guard model.store.folder(folder)?.isPinned != pinned else { return }
        } else {
            guard let id = model.draggingTabID, model.store.tab(id)?.isPinned != pinned else { return }
        }
        model.moveDraggedTab(toPinned: pinned)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        model.endDrag()
        return true
    }
}

/// Shown in place of the pinned section while a tab is dragged and nothing is pinned yet.
struct PinDropZone: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "pin")
            Text("Drop here to pin")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .foregroundStyle(Color.secondary.opacity(0.5)))
    }
}
