import SwiftUI

/// One choice from a list, as a button showing the current choice that opens a Wisp pop-up card of the others
/// (a check beside the chosen one), in place of macOS's pop-up button and menu.
///
/// Why: a stock `Picker` opens an `NSMenu` in macOS's style and draws a bezeled pop-up button in the system
/// accent. This one opens on `.wispPopover` like every other Wisp card. Arrow keys move through the list, Return
/// picks, Escape closes; VoiceOver reads the label and current choice and can step through the choices.
public struct WispMenuPicker<Value: Hashable>: View {
    /// `.row` puts the label on the leading side and the button on the trailing side (a settings row);
    /// `.compact` is the button alone (the label is still read by VoiceOver).
    public enum Layout: Sendable { case row, compact }

    let label: String
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String
    let icon: ((Value) -> String?)?
    let subtitle: String?
    let layout: Layout
    @State private var isOpen = false

    public init(_ label: String, selection: Binding<Value>, options: [Value], layout: Layout = .row,
                subtitle: String? = nil, icon: ((Value) -> String?)? = nil, title: @escaping (Value) -> String) {
        self.label = label
        _selection = selection
        self.options = options
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
        self.layout = layout
    }

    public var body: some View {
        Group {
            switch layout {
            case .row:
                HStack(spacing: 12) {
                    WispLabelStack {
                        Text(label)
                        if let subtitle { Text(subtitle) }
                    }
                    .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    button
                }
            case .compact:
                button
            }
        }
    }

    /// The button is the one accessibility element: VoiceOver reads the label and the current choice, opens the
    /// card on press, and steps through the choices with its adjust gesture (↑/↓ with VO keys).
    /// (A stock `Picker` as `accessibilityRepresentation` left the control out of the accessibility tree on macOS.)
    private var button: some View {
        WispMenuButton(title: title(selection), symbol: icon?(selection), isOpen: isOpen) { isOpen.toggle() }
            .accessibilityLabel(label)
            .accessibilityValue(title(selection))
            .accessibilityHint(subtitle ?? "Shows the choices")
            .accessibilityAdjustableAction { direction in
                guard let index = options.firstIndex(of: selection) else { return }
                switch direction {
                case .increment: if index + 1 < options.count { selection = options[index + 1] }
                case .decrement: if index > 0 { selection = options[index - 1] }
                @unknown default: break
                }
            }
            .wispPopover(isPresented: $isOpen) {
                WispMenuList(options: options, selection: selection, title: title, icon: icon) { picked in
                    selection = picked
                    isOpen = false
                }
            }
    }
}

/// The button part of a Wisp menu: the current value and a small up-down chevron on a soft fill.
public struct WispMenuButton: View {
    let title: String
    let symbol: String?
    let isOpen: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.controlSize) private var controlSize

    public init(title: String, symbol: String? = nil, isOpen: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isOpen = isOpen
        self.action = action
    }

    public var body: some View {
        let height: CGFloat = controlSize == .small || controlSize == .mini ? 22 : 26
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(.secondary) }
                Text(title)
                    .font(.system(size: controlSize == .small ? 11.5 : 12.5, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(height: height)
            .background(shape.fill(Color.primary.opacity(isOpen ? 0.12 : hovering ? 0.1 : 0.06)))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
            .overlay(WispFocusRing(shape))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary.opacity(0.88))
        .onHover { hovering = $0 }
    }
}

/// The list inside a Wisp menu card: one row per option, the chosen one checked, the highlighted one filled with
/// the window's tint. Keyboard: ↑/↓ move, Return or Space picks.
public struct WispMenuList<Value: Hashable>: View {
    let options: [Value]
    let selection: Value
    let title: (Value) -> String
    let icon: ((Value) -> String?)?
    let pick: (Value) -> Void
    @State private var highlighted: Value?
    @FocusState private var focused: Bool

    public init(options: [Value], selection: Value, title: @escaping (Value) -> String,
                icon: ((Value) -> String?)? = nil, pick: @escaping (Value) -> Void) {
        self.options = options
        self.selection = selection
        self.title = title
        self.icon = icon
        self.pick = pick
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(options, id: \.self) { option in
                    row(option)
                }
            }
            .padding(5)
        }
        .scrollIndicators(.never)
        .frame(minWidth: 170, maxHeight: 340)
        .fixedSize(horizontal: false, vertical: options.count <= 10)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear {
            highlighted = selection
            focused = true
        }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.return) { pickHighlighted() }
        .onKeyPress(.space) { pickHighlighted() }
    }

    private func row(_ option: Value) -> some View {
        let isHighlighted = option == highlighted
        return Button { pick(option) } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(option == selection ? 1 : 0)
                    .frame(width: 12)
                if let symbol = icon?(option) {
                    Image(systemName: symbol).font(.system(size: 12)).frame(width: 16)
                }
                Text(title(option))
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer(minLength: 12)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .foregroundStyle(isHighlighted ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isHighlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { if $0 { highlighted = option } }
        .accessibilityAddTraits(option == selection ? .isSelected : [])
    }

    private func move(_ delta: Int) {
        guard !options.isEmpty else { return }
        let current = highlighted.flatMap { options.firstIndex(of: $0) } ?? (delta > 0 ? -1 : options.count)
        highlighted = options[min(max(current + delta, 0), options.count - 1)]
    }

    private func pickHighlighted() -> KeyPress.Result {
        guard let highlighted else { return .ignored }
        pick(highlighted)
        return .handled
    }
}
