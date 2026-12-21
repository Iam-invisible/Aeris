import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ Spaces: the Spaces you have, one-click ideas, and the full editor for anything else.
struct SpacesStep: View {
    let settings: SettingsStore
    let deleteSpace: (Space) -> Void
    @State private var editor: SpaceEditorState?

    private static let ideas: [(name: String, icon: String, color: SpaceColor)] = [
        ("Work", "wisp.work", .ocean),
        ("Personal", "wisp.heart", .silver),
        ("Projects", "wisp.code", .sunset),
        ("School", "wisp.study", .mint),
    ]

    var body: some View {
        let spaces = settings.settings.spaces
        VStack(alignment: .leading, spacing: 20) {
            SetupGroup(title: "Your Spaces") {
                ForEach(spaces) { space in
                    HStack(spacing: 10) {
                        SpaceBadge(space: space)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(space.name)
                            if space.isolatesData {
                                Text("Own cookies and logins").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Edit…") { editor = SpaceEditorState(space: space, isNew: false) }
                        if spaces.count > 1 {
                            Button { deleteSpace(space) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.wispText)
                            .wispHelp("Remove \(space.name)")
                            .accessibilityLabel("Remove \(space.name)")
                        }
                    }
                }
            }
            SetupGroup(title: "Add one",
                       footnote: "Spaces made here can be renamed later. To keep a Space's logins separate, choose Custom.") {
                WispFlowLayout(spacing: 8) {
                    ForEach(Self.ideas.filter { idea in !spaces.contains { $0.name == idea.name } }, id: \.name) { idea in
                        Button {
                            withMotion(settings.settings.motion) {
                                _ = settings.saveSpace(Space(name: idea.name, icon: idea.icon, color: idea.color))
                            }
                        } label: {
                            Label { Text(idea.name) } icon: { SpaceIconView(idea.icon, size: 12) }
                        }
                    }
                    Button {
                        editor = SpaceEditorState(space: Space(name: "", icon: Space.iconChoices.first ?? "wisp.spark",
                                                               color: SpaceColor.allCases[spaces.count % SpaceColor.allCases.count]),
                                                  isNew: true)
                    } label: {
                        Label("Custom…", systemImage: "plus")
                    }
                }
            }
        }
        .wispSheet(item: $editor) { state in
            SpaceEditorSheet(editor: state, onCancel: { editor = nil }) { edited in
                editor = nil
                withMotion(settings.settings.motion) { _ = settings.saveSpace(edited.space) }
            }
        }
    }
}

/// A Space's icon in lists (Settings ▸ Spaces, setup): the glyph in ink on a soft neutral tile.
///
/// Why: a white glyph on a full color gradient looked loud next to Wisp's black-and-white chrome. The Space's color
/// still shows where it matters: the window, the sidebar's current Space and the editor's color choice.
struct SpaceBadge: View {
    let space: Space
    var size: CGFloat = 26
    var shape: BadgeShape = .rounded

    enum BadgeShape { case rounded, circle }

    var body: some View {
        SpaceIconView(space.icon, size: size * 0.46)
            .foregroundStyle(Color.primary.opacity(0.75))
            .frame(width: size, height: size)
            .background {
                switch shape {
                case .rounded:
                    RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                        .strokeBorder(Color.primary.opacity(0.08))
                case .circle:
                    Circle().fill(Color.primary.opacity(0.06)).strokeBorder(Color.primary.opacity(0.08))
                }
            }
            .accessibilityHidden(true)
    }
}
