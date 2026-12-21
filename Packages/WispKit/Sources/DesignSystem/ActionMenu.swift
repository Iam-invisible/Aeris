import SwiftUI

/// A small button that opens a Wisp menu card of actions ("…" on an extension, the compact bar's Space menu), in
/// place of a `Menu` that would open macOS's menu. Put `Button`s, `Toggle`s, `WispSubmenu`s and `WispMenuDivider`s
/// in it; choosing an action closes it.
public struct WispActionMenu<Label: View, Content: View>: View {
    let accessibilityLabel: String
    let label: Label
    let content: Content
    @State private var isOpen = false

    public init(_ accessibilityLabel: String, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.accessibilityLabel = accessibilityLabel
        self.content = content()
        self.label = label()
    }

    public var body: some View {
        let binding = $isOpen
        Button { isOpen.toggle() } label: {
            label
                .contentShape(Rectangle())
                .overlay(WispFocusRing(RoundedRectangle(cornerRadius: 7, style: .continuous)))
        }
        .buttonStyle(.wispText)
        .accessibilityLabel(accessibilityLabel)
        .wispPopover(isPresented: $isOpen) {
            WispMenuCard(dismiss: WispMenuDismissAction { binding.wrappedValue = false }) { content }
        }
    }
}

/// Closes the Wisp menu card a row is in. Rows call it after their action; outside a card it does nothing.
public struct WispMenuDismissAction: Sendable {
    let action: @MainActor @Sendable () -> Void

    public init(_ action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction() {
        action()
    }
}

public extension EnvironmentValues {
    /// Closes the menu card this view is in.
    @Entry var wispMenuDismiss = WispMenuDismissAction {}
}

/// The inside of every Wisp menu card (action menus, right-click menus): rows of `Button`s, `Toggle`s as check
/// rows, `Label`s with their icon in a fixed column, and long menus scrolling.
///
/// Why: one look for every list of actions in Wisp, instead of macOS's menus. Rows close the card after their
/// action, like a menu.
public struct WispMenuCard<Content: View>: View {
    let dismiss: WispMenuDismissAction
    let content: Content

    public init(dismiss: WispMenuDismissAction, @ViewBuilder content: () -> Content) {
        self.dismiss = dismiss
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) { content }
                .padding(5)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .frame(minWidth: 200, maxWidth: 340, maxHeight: 480, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .buttonStyle(WispMenuRowStyle())
        .toggleStyle(WispMenuToggleStyle())
        .labelStyle(WispMenuLabelStyle())
        .environment(\.wispMenuDismiss, dismiss)
    }
}

/// A row in a Wisp menu card: full width, filled with the window's tint under the pointer, red for destructive
/// actions. Closes the card, then runs the action.
public struct WispMenuRowStyle: PrimitiveButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispMenuRowButton(configuration: configuration)
    }
}

private struct WispMenuRowButton: View {
    let configuration: PrimitiveButtonStyleConfiguration
    @Environment(\.wispMenuDismiss) private var dismiss

    var body: some View {
        Button(role: configuration.role) {
            dismiss()
            configuration.trigger()
        } label: {
            configuration.label
        }
        .buttonStyle(WispMenuRowLook())
    }
}

/// How a menu row looks (no behavior): used by rows, check rows and submenu headers.
struct WispMenuRowLook: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        WispMenuRow(label: configuration.label, isDestructive: configuration.role == .destructive)
    }
}

private struct WispMenuRow<Label: View>: View {
    let label: Label
    let isDestructive: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let lit = hovering && isEnabled
        label
            .font(.system(size: 13))
            .lineLimit(1)
            .labelStyle(WispMenuLabelStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .frame(minHeight: 26)
            .foregroundStyle(lit ? AnyShapeStyle(Color.white)
                             : isDestructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.primary))
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(lit ? AnyShapeStyle(isDestructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                          : AnyShapeStyle(Color.clear)))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .overlay(WispFocusRing(RoundedRectangle(cornerRadius: 6, style: .continuous)))
    }
}

/// A `Label` in a menu row: the icon in a fixed column so titles line up.
struct WispMenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.system(size: 12))
                .frame(width: 16)
            configuration.title
        }
    }
}

/// A `Toggle` in a menu card: a check row. Choosing it flips the toggle and closes the card.
public struct WispMenuToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .opacity(configuration.isOn ? 1 : 0)
                    .frame(width: 12)
                    .accessibilityHidden(true)
                configuration.label
            }
        }
        .buttonStyle(WispMenuRowStyle())
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// A submenu inside a Wisp menu card ("Move to Space", "Add to Folder"): a row with a chevron that opens its
/// rows in place, indented under it, instead of a second menu flying out to the side.
public struct WispSubmenu<Content: View>: View {
    let title: String
    let systemImage: String?
    let content: Content
    @State private var isOpen = false
    @Environment(\.wispMotion) private var motion

    public init(_ title: String, systemImage: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Button { withMotion(motion) { isOpen.toggle() } } label: {
                HStack(spacing: 8) {
                    if let systemImage {
                        Image(systemName: systemImage).font(.system(size: 12)).frame(width: 16)
                    }
                    Text(title)
                    Spacer(minLength: 12)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .opacity(0.6)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(WispMenuRowLook())
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows more choices")
            if isOpen {
                VStack(alignment: .leading, spacing: 1) { content }
                    .padding(.leading, 14)
                    .transition(.opacity)
            }
        }
    }
}

/// A thin line between groups of rows in a menu card.
public struct WispMenuDivider: View {
    public init() {}

    public var body: some View {
        WispDivider()
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
    }
}

/// A small gray heading over a group of rows in a menu card.
public struct WispMenuHeader: View {
    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 1)
            .accessibilityAddTraits(.isHeader)
    }
}
