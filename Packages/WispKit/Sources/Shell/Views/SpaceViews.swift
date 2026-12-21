import BrowserCore
import DesignSystem
import SwiftUI

/// The Space being created or edited in `SpaceEditorSheet`.
struct SpaceEditorState: Identifiable {
    var space: Space
    let isNew: Bool
    var id: UUID { space.id }
}

/// The row of Space icons at the bottom of the sidebar. Click to switch, right-click to edit or delete,
/// "+" for a new Space. ⌃1…⌃9 and a two-finger swipe on the sidebar switch too.
struct SpaceSwitcher: View {
    let model: BrowserWindowModel
    /// A column, for the compact sidebar.
    var isVertical = false
    @Namespace private var namespace

    var body: some View {
        let spaces = model.spaces
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        layout {
            ForEach(Array(spaces.enumerated()), id: \.element.id) { index, space in
                SpaceIconButton(space: space, number: index + 1, isCurrent: space.id == model.spaceID,
                                namespace: namespace, model: model)
            }
            IconButton(WispIcon.newTab, help: "New Space", size: 24) { model.beginNewSpace() }
        }
    }
}

private struct SpaceIconButton: View {
    let space: Space
    let number: Int
    let isCurrent: Bool
    let namespace: Namespace.ID
    let model: BrowserWindowModel
    @State private var hovering = false
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Sage: black in light mode, pale sage in dark mode, like the design's pills.
        let dot = WispSage.pill(scheme, sage: sage)
        Button { model.switchSpace(to: space.id) } label: {
            // The current Space is a filled ink dot with its icon knocked out in paper: one quiet accent, no color.
            SpaceIconView(space.icon, size: 11)
                .foregroundStyle(isCurrent ? AnyShapeStyle(dot.text)
                                           : AnyShapeStyle(Color.primary.opacity(hovering ? 0.7 : 0.45)))
                .frame(width: 24, height: 24)
                .background {
                    if isCurrent {
                        Circle().fill(dot.fill).padding(1)
                            .matchedGeometryEffect(id: "space", in: namespace)
                    } else if hovering {
                        Circle().fill(Color.primary.opacity(0.07))
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(number <= 9 ? "\(space.name) (⌃\(number))" : space.name)
        .spaceLinkTarget(space, model: model)
        .accessibilityLabel(space.name)
        .accessibilityAddTraits(isCurrent ? [.isSelected] : [])
        .wispContextMenu { SpaceContextMenu(space: space, model: model) }
    }
}

struct SpaceContextMenu: View {
    let space: Space
    let model: BrowserWindowModel

    var body: some View {
        Button("Edit Space…") { model.beginEditSpace(space.id) }
        WispSubmenu("Place") {
            ForEach(SpacePlace.allCases) { place in
                Toggle(place.title, isOn: Binding(get: { space.place == place }, set: { on in
                    guard on else { return }
                    var edited = space
                    edited.place = place
                    _ = model.settings.saveSpace(edited)
                }))
            }
        }
        Button("Delete Space…") { model.requestDeleteSpace(space.id) }
            .disabled(model.spaces.count < 2)
        WispMenuDivider()
        Button("New Space…") { model.beginNewSpace() }
    }
}

/// The current Space's name above its tabs (sidebar layouts, when there's more than one Space).
struct SpaceHeader: View {
    let model: BrowserWindowModel
    /// The Space this header names. Passed in, so a header sliding out during a switch keeps its own name.
    let space: Space?

    var body: some View {
        if let space, model.spaces.count > 1 || model.paper != nil {
            HStack(spacing: 6) {
                // Just the name, in sentence case and Wisp's wide type at a calm size: "Study", not
                // "STUDY · SPACE 3". The icon is already in the row at the bottom.
                Text(title(space))
                    .wispTitleFont(12)
                    .foregroundStyle(.primary.opacity(0.78))
                    .lineLimit(1)
                    .contentTransition(.opacity)
                if space.isolatesData {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .wispHelp("This Space keeps its own cookies and logins")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.top, 2)
            .contentShape(Rectangle())
            .wispContextMenu { SpaceContextMenu(space: space, model: model) }
        }
    }

    /// The Space's own name; on paper, a never-renamed "Space 3" shows its place ("Study") instead.
    private func title(_ space: Space) -> String {
        let isDefaultName = space.name.wholeMatch(of: /Space \d+/) != nil
        return model.paper != nil && isDefaultName ? space.place.title : space.name
    }
}

/// A Space menu for the compact tab bar, which has no room for the icon row.
struct SpaceMenuButton: View {
    let model: BrowserWindowModel

    var body: some View {
        let current = model.currentSpace
        WispActionMenu(current.map { "Space: \($0.name)" } ?? "Spaces") {
            ForEach(model.spaces) { space in
                Button {
                    model.switchSpace(to: space.id)
                } label: {
                    Label {
                        Text(space.name)
                    } icon: {
                        if space.id == model.spaceID {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                        } else {
                            SpaceIconView(space.icon, size: 11)
                        }
                    }
                }
            }
            WispMenuDivider()
            Button("New Space…") { model.beginNewSpace() }
            Button("Edit Space…") { model.beginEditSpace() }
            Button("Delete Space…", role: .destructive) { model.requestDeleteSpace() }.disabled(model.spaces.count < 2)
        } label: {
            SpaceIconView(current?.icon ?? "square.stack", size: 12)
                .foregroundStyle(.primary)
                .frame(width: 28, height: 28)
        }
        .wispHelp(current.map { "Space: \($0.name)" } ?? "Spaces")
    }
}

/// Name, icon and color for a Space, plus (for a new one) whether it keeps its own cookies and logins.
/// Creating or editing a Space: name, color, icon, and (only when new) whether it keeps its own data.
/// Used from the sidebar, Settings ▸ Spaces and setup, so it only reports back through closures.
struct SpaceEditorSheet: View {
    @State var editor: SpaceEditorState
    let onCancel: () -> Void
    let onSave: (SpaceEditorState) -> Void
    @FocusState private var nameFocused: Bool

    private let columns = Array(repeating: GridItem(.fixed(30), spacing: 6), count: 8)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(editor.isNew ? "New Space" : "Edit Space")
                .wispTitleFont(15)
                .accessibilityAddTraits(.isHeader)

            TextField("Name", text: $editor.space.name)
                .focused($nameFocused)
                .wispField(isFocused: nameFocused)
                .onSubmit { save() }

            VStack(alignment: .leading, spacing: 8) {
                WispSectionHeader("What's it for?")
                PlacePicker(place: Binding(get: { editor.space.place }, set: { place in
                    // A Space still on a default icon takes the new place's icon.
                    let defaults = Set(SpacePlace.allCases.map(\.defaultIcon) + ["wisp.spark"])
                    if defaults.contains(editor.space.icon) { editor.space.icon = place.defaultIcon }
                    editor.space.place = place
                }))
            }

            VStack(alignment: .leading, spacing: 8) {
                WispSectionHeader("Color")
                HStack(spacing: 8) {
                    ForEach(SpaceColor.allCases) { color in
                        let theme = WispTheme.space(color)
                        Button { editor.space.color = color } label: {
                            Circle()
                                .fill(theme.swatch)
                                .frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(editor.space.color == color ? 0.7 : 0),
                                                               lineWidth: 2).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .wispHelp(color.displayName)
                        .accessibilityLabel(color.displayName)
                        .accessibilityAddTraits(editor.space.color == color ? [.isSelected] : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                WispSectionHeader("Icon")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(Space.iconChoices, id: \.self) { icon in
                        // An older Space's SF Symbol counts as the Wisp icon that replaced it.
                        let selected = editor.space.icon == icon
                            || (WispIcon(spaceName: editor.space.icon).map { $0 == WispIcon(spaceName: icon) } ?? false)
                        Button { editor.space.icon = icon } label: {
                            SpaceIconView(icon, size: 13)
                                .frame(width: 30, height: 30)
                                .foregroundStyle(Color.primary.opacity(selected ? 0.95 : 0.6))
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(selected ? 0.12 : 0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(selected ? 0.5 : 0), lineWidth: 1.25))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Space.iconName(icon))
                        .accessibilityAddTraits(selected ? [.isSelected] : [])
                    }
                }
            }

            if editor.isNew {
                Toggle(isOn: $editor.space.isolatesData) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keep its own cookies and logins")
                        Text("Sign in to different accounts here. You can't change this later.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            } else if editor.space.isolatesData {
                Label("Keeps its own cookies and logins", systemImage: "lock.shield")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Toggle(isOn: $editor.space.isLocked) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lock with Touch ID")
                    Text("Its tabs stay hidden until you unlock it. It locks again when your Mac locks or you've been away from \(Brand.name).")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button(editor.isNew ? "Create Space" : "Save") { save() }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { nameFocused = true }
    }

    private func save() { onSave(editor) }
}
