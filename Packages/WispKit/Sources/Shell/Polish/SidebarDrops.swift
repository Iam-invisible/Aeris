import AppKit
import BrowserCore
import DesignSystem
import Notes
import SwiftUI
import UniformTypeIdentifiers
import WebEngine

/// Targets for content dragged from a page. Internal tab drags keep their move semantics.
extension View {
    func spaceLinkTarget(_ space: Space, model: BrowserWindowModel) -> some View {
        modifier(SpaceLinkTarget(space: space, model: model))
    }

    func imageDownloadTarget(_ model: BrowserWindowModel) -> some View {
        modifier(ImageDownloadTarget(model: model))
    }

    func noteDropTarget(_ model: BrowserWindowModel, scratchpad: Bool = false) -> some View {
        modifier(NoteDropTarget(model: model, scratchpad: scratchpad))
    }
}

private struct SpaceLinkTarget: ViewModifier {
    let space: Space
    let model: BrowserWindowModel
    @State private var over = false

    func body(content: Content) -> some View {
        content.background(Circle().fill(Color.accentColor.opacity(over ? 0.25 : 0)))
            .dropDestination(for: URL.self) { urls, _ in
                guard !model.isSpaceHidden(space.id), !model.isPrivate, !model.isLockedOut else { return false }
                if let id = model.draggingTabID {
                    if model.spaceID != space.id { model.moveTab(id, toSpace: space.id) }
                    model.endDrag()
                    return true
                }
                let pages = urls.filter(CanvasCard.accepts)
                guard !pages.isEmpty else { return false }
                let store = model.ensureStore(space.id)
                for url in pages {
                    store.add(BrowserTab(url: url), placement: .end, select: store.tabs.isEmpty)
                }
                model.sessionChanged()
                model.showPageToolNote("Added to \(space.name)")
                return true
            } isTargeted: { over = $0 }
    }
}

private struct NoteDropTarget: ViewModifier {
    let model: BrowserWindowModel
    let scratchpad: Bool
    @State private var over = false

    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(over ? 0.2 : 0)))
            .dropDestination(for: String.self) { strings, _ in
                let text = strings.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                guard model.isEnabled(.notes), model.canUseBoards, !text.isEmpty, model.draggingTabID == nil,
                      let notes = model.powerTools?.notes else { return false }
                let site = scratchpad ? nil : model.noteSite
                notes.append(text, toSite: site)
                model.showPageToolNote(site == nil ? "Added to scratchpad" : "Added to site notes")
                return true
            } isTargeted: { over = $0 }
    }
}

private struct ImageDownloadTarget: ViewModifier {
    let model: BrowserWindowModel
    @State private var over = false

    func body(content: Content) -> some View {
        content.background(Circle().fill(Color.accentColor.opacity(over ? 0.25 : 0)))
            .onDrop(of: [.image, .url], isTargeted: $over) { providers in
                guard let provider = providers.first, !model.isLockedOut, model.draggingTabID == nil else { return false }
                let space = model.spaceID
                if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                    provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                        Task { @MainActor in
                            guard model.spaceID == space, !model.isLockedOut else { return }
                            guard let data, let bitmap = NSBitmapImageRep(data: data),
                                  let png = bitmap.representation(using: .png, properties: [:]),
                                  (try? DownloadManager.shared.saveDroppedImage(png, isPrivate: model.isPrivate)) != nil else {
                                model.showPageToolNote("Couldn’t save that image")
                                return
                            }
                            model.showsDownloads = true
                        }
                    }
                } else {
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        Task { @MainActor in
                            guard let url, CanvasCard.accepts(url), model.spaceID == space, !model.isLockedOut else { return }
                            model.startDownload(url)
                        }
                    }
                }
                return true
            }
    }
}
