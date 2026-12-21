import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

private extension UTType {
    static let spaceRow = UTType(exportedAs: "com.wisp.browser.space-row")
}

private struct SpaceDrag: Codable, Transferable {
    let id: UUID
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .spaceRow).visibility(.ownProcess)
    }
}

/// Settings ▸ Spaces: every Space with its icon and color; add, edit, reorder or delete them.
struct SpacesSettingsPane: View {
    let settings: SettingsStore
    let deleteSpace: (Space) -> Void
    @State private var target: UUID?
    @State private var editor: SpaceEditorState?

    var body: some View {
        let spaces = settings.settings.spaces
        Form {
            Section {
                ForEach(Array(spaces.enumerated()), id: \.element.id) { index, space in
                    SpaceSettingsRow(space: space, canDelete: spaces.count > 1,
                                     canMoveUp: index > 0, canMoveDown: index < spaces.count - 1,
                                     edit: { editor = SpaceEditorState(space: space, isNew: false) },
                                     delete: { deleteSpace(space) },
                                     move: { offset in move(space.id, to: index + offset) })
                        .contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(Color.accentColor.opacity(target == space.id ? 0.14 : 0)))
                        .dropDestination(for: SpaceDrag.self) { items, _ in
                            guard let id = items.first?.id, id != space.id,
                                  let position = settings.settings.spaces.firstIndex(where: { $0.id == space.id }),
                                  settings.settings.spaces.contains(where: { $0.id == id }) else { return false }
                            move(id, to: position)
                            return true
                        } isTargeted: { hovering in
                            if hovering { target = space.id } else if target == space.id { target = nil }
                        }
                }
                Button {
                    editor = SpaceEditorState(space: Space(name: "", icon: Space.iconChoices.first ?? "wisp.spark",
                                                           color: SpaceColor.allCases[spaces.count % SpaceColor.allCases.count]),
                                              isNew: true)
                } label: {
                    Label("New Space…", systemImage: "plus")
                }
            } header: {
                Text("Your Spaces")
            } footer: {
                Text("Spaces keep different kinds of browsing apart. A Space with its own cookies and logins lets you be signed in to two accounts at once; that choice is made when the Space is created. Drag a Space onto another row to take its position, or use the arrows.")
            }
        }
        .formStyle(.wisp)
        .wispSheet(item: $editor) { state in
            SpaceEditorSheet(editor: state, onCancel: { editor = nil }) { edited in
                editor = nil
                settings.saveSpace(edited.space)
            }
        }
    }

    private func move(_ id: UUID, to position: Int) {
        withMotion(settings.settings.motion) {
            settings.update { $0.spaces = SpaceList.moving(id, to: position, in: $0.spaces) }
        }
    }
}

private struct SpaceSettingsRow: View {
    let space: Space
    let canDelete: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let edit: () -> Void
    let delete: () -> Void
    let move: (Int) -> Void

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
                SpaceBadge(space: space)
                VStack(alignment: .leading, spacing: 1) {
                    Text(space.name)
                    if space.isolatesData {
                        Text("Own cookies and logins").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .contentShape(Rectangle())
            .draggable(SpaceDrag(id: space.id))
            Spacer()
            Button { move(-1) } label: { Image(systemName: "chevron.up") }
                .disabled(!canMoveUp)
                .accessibilityLabel("Move \(space.name) up")
            Button { move(1) } label: { Image(systemName: "chevron.down") }
                .disabled(!canMoveDown)
                .accessibilityLabel("Move \(space.name) down")
            Button("Edit…", action: edit)
                .accessibilityLabel("Edit \(space.name)")
            Button(role: .destructive, action: delete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.wispText)
            .disabled(!canDelete)
            .wispHelp(canDelete ? "Delete Space" : "You need at least one Space")
            .accessibilityLabel("Delete \(space.name)")
        }
        .wispContextMenu {
            Button("Edit…", action: edit)
            Button("Move Up") { move(-1) }.disabled(!canMoveUp)
            Button("Move Down") { move(1) }.disabled(!canMoveDown)
            WispMenuDivider()
            Button("Delete…", role: .destructive, action: delete).disabled(!canDelete)
        }
        .accessibilityAction(named: "Move up") { if canMoveUp { move(-1) } }
        .accessibilityAction(named: "Move down") { if canMoveDown { move(1) } }
    }
}
