import AppKit
import SwiftUI

// Wisp's sheets and dialogs, drawn inside the window like its pop-ups (see `Popover.swift`): a card on a soft
// scrim in the middle of the window, in place of macOS's sheet that drops from the title bar, `.alert`,
// `.confirmationDialog` and `NSAlert`.

/// Closes the Wisp sheet a view is in. Use it where a `.sheet` would use `@Environment(\.dismiss)`.
public struct WispDismissAction: Sendable {
    let action: @MainActor @Sendable () -> Void

    public init(_ action: @escaping @MainActor @Sendable () -> Void) {
        self.action = action
    }

    @MainActor public func callAsFunction() {
        action()
    }
}

public extension EnvironmentValues {
    /// Closes the Wisp sheet this view is in (does nothing outside one).
    @Entry var wispDismiss = WispDismissAction {}
}

public extension View {
    /// Shows `content` as a Wisp sheet while `isPresented` is true. Escape closes it; so does
    /// `@Environment(\.wispDismiss)`. The window's root needs `.wispControls()` (which hosts sheets).
    func wispSheet<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(WispSheetAnchor(isPresented: isPresented, card: content))
    }

    /// Shows a Wisp sheet for `item` while it isn't nil.
    func wispSheet<Item: Identifiable, Content: View>(item: Binding<Item?>,
                                                      @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        let isPresented = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(WispSheetAnchor(isPresented: isPresented, itemID: item.wrappedValue.map { AnyHashable($0.id) },
                                        card: { item.wrappedValue.map(content) }))
    }

    /// Asks before doing something, as a Wisp dialog: a title, an optional line, Cancel and the action's button
    /// (red when `destructive`). Replaces `.alert` and `.confirmationDialog` in Wisp's own UI.
    func wispConfirm(_ title: String, isPresented: Binding<Bool>, message: String? = nil, confirm: String,
                     destructive: Bool = false, action: @escaping () -> Void) -> some View {
        wispSheet(isPresented: isPresented) {
            WispConfirmDialog(title: title, message: message, confirm: confirm, destructive: destructive,
                              action: action)
        }
    }
}

struct WispSheetItem: Identifiable {
    let id: AnyHashable
    let content: AnyView
    let dismiss: @MainActor () -> Void
}

struct WispSheetKey: PreferenceKey {
    static var defaultValue: [WispSheetItem] { [] }

    static func reduce(value: inout [WispSheetItem], nextValue: () -> [WispSheetItem]) {
        value += nextValue()
    }
}

struct WispSheetAnchor<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    var itemID: AnyHashable?
    let card: () -> Card
    @State private var id = UUID()

    func body(content: Content) -> some View {
        let binding = $isPresented
        let key = AnyHashable([AnyHashable(id), itemID ?? AnyHashable(0)])
        let card = card
        return content.transformPreference(WispSheetKey.self) { value in
            guard binding.wrappedValue else { return }
            value.append(WispSheetItem(id: key, content: AnyView(card()), dismiss: { binding.wrappedValue = false }))
        }
    }
}

/// Keep browser shortcuts from acting on the page while a modal card owns the keyboard.
@MainActor
public enum WispSheetState {
    private static let markers = NSHashTable<NSView>.weakObjects()

    public static func isPresent(in window: NSWindow) -> Bool {
        markers.allObjects.contains { $0.window === window }
    }

    fileprivate struct Marker: NSViewRepresentable {
        func makeNSView(context: Context) -> NSView {
            let view = NSView(frame: .zero)
            markers.add(view)
            return view
        }

        func updateNSView(_ nsView: NSView, context: Context) {}
    }
}

struct WispSheetHost: ViewModifier {
    @State private var covered = false
    @Environment(\.wispMotion) private var motion

    func body(content: Content) -> some View {
        // Disable only the content below this level. A confirmation can cover another sheet.
        content.disabled(covered).accessibilityHidden(covered).overlayPreferenceValue(WispSheetKey.self) { items in
            ZStack {
                if let item = items.last {
                    Color.black.opacity(0.16)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {}
                        .transition(.opacity)
                        .accessibilityHidden(true)
                    WispSheetCard(item: item)
                        .background(WispSheetState.Marker())
                        .id(item.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .onChange(of: !items.isEmpty, initial: true) { _, showing in covered = showing }
            .animation(motion.animation, value: items.last?.id)
        }
    }
}

struct WispSheetCard: View {
    let item: WispSheetItem
    @Environment(\.wispMotion) private var motion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dismiss = item.dismiss
        let motion = motion
        GeometryReader { proxy in
            item.content
                // A sheet's own confirm (Delete…?) shows over the sheet.
                .modifier(WispSheetHost())
                .environment(\.wispDismiss, WispDismissAction { withMotion(motion) { dismiss() } })
                .buttonStyle(.wispSecondary)
                .formStyle(.wispInline)
                .background(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.55 : 0.7))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .wispSurface(cornerRadius: 18)
                .wispShadow(radius: 34, y: 14, opacity: 0.28)
                .frame(maxWidth: proxy.size.width - 48, maxHeight: proxy.size.height - 48)
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    Button("Close") { withMotion(motion) { dismiss() } }
                        .keyboardShortcut(.cancelAction)
                        .disabled(WispPopoverState.isOpen)
                        .frame(width: 0, height: 0)
                        .opacity(0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// The inside of a Wisp dialog or small sheet: an optional icon, a title in the brand type, an optional line, any
/// content, and the buttons at the bottom right (the last one is the main action).
public struct WispDialog<Icon: View, Content: View, Actions: View>: View {
    let title: String
    let message: String?
    let width: CGFloat
    let icon: Icon
    let content: Content
    let actions: Actions

    public init(_ title: String, message: String? = nil, width: CGFloat = 380,
                @ViewBuilder icon: () -> Icon = { EmptyView() },
                @ViewBuilder content: () -> Content = { EmptyView() },
                @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.message = message
        self.width = width
        self.icon = icon()
        self.content = content()
        self.actions = actions()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .wispTitleFont(15)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let message {
                        Text(message)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            content
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                actions
            }
        }
        .padding(20)
        .frame(width: width)
    }
}

/// `wispConfirm`'s dialog.
struct WispConfirmDialog: View {
    let title: String
    let message: String?
    let confirm: String
    let destructive: Bool
    let action: () -> Void
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        WispDialog(title, message: message) {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(confirm) {
                dismiss()
                action()
            }
            .buttonStyle(destructive ? .wispDestructive : .wispPrimary)
            .keyboardShortcut(.defaultAction)
        }
    }
}

// MARK: - Alerts from AppKit code

/// A question for the user from code that isn't a view (an app action, a page's `confirm()`), drawn as a Wisp
/// dialog in the window it's about. Falls back to `NSAlert` when that window has no Wisp host (or there is no
/// window).
public struct WispAlert: Sendable {
    public struct Action: Sendable {
        public enum Role: Sendable { case normal, primary, destructive, cancel }
        public let title: String
        public let role: Role

        public init(_ title: String, role: Role = .normal) {
            self.title = title
            self.role = role
        }
    }

    public var title: String
    public var message: String?
    /// In the order they're shown, left to right; Escape picks the `.cancel` one, Return the `.primary` or
    /// `.destructive` one.
    public var actions: [Action]
    /// A text field (a page's `prompt()`, a name), with its placeholder and starting text.
    public var field: (placeholder: String, text: String)?
    /// A choice from a short list (Clear History's time range), with the one chosen at first.
    public var choices: (options: [String], selected: Int)?
    /// A picture beside the title (an extension's icon).
    public var image: NSImage? {
        get { imageBox?.image }
        set { imageBox = newValue.map(ImageBox.init) }
    }
    private var imageBox: ImageBox?

    public init(_ title: String, message: String? = nil, actions: [Action]) {
        self.title = title
        self.message = message
        self.actions = actions
    }

    /// What the user did: the action's index in `actions`, and the field's text and the choice, if any.
    public struct Response: Sendable {
        public let action: Int
        public let text: String
        public let choice: Int
    }

    /// `NSImage` isn't `Sendable`; alerts only ever live on the main actor.
    private final class ImageBox: @unchecked Sendable {
        let image: NSImage
        init(_ image: NSImage) { self.image = image }
    }
}

/// Shows `WispAlert`s in the windows that host them (`.wispControls()` registers each window).
@MainActor
public enum WispAlertCenter {
    private static var queues: [ObjectIdentifier: WeakQueue] = [:]

    private struct WeakQueue {
        weak var queue: WispAlertQueue?
    }

    static func register(_ queue: WispAlertQueue, for window: NSWindow) {
        queues = queues.filter { $0.value.queue != nil }
        queues[ObjectIdentifier(window)] = WeakQueue(queue: queue)
    }

    /// Asks in `window` (as a Wisp dialog when it can) and returns what the user picked.
    public static func run(_ alert: WispAlert, in window: NSWindow?) async -> WispAlert.Response {
        if let window, let queue = queues[ObjectIdentifier(window)]?.queue {
            return await withCheckedContinuation { continuation in
                queue.enqueue(alert) { continuation.resume(returning: $0) }
            }
        }
        return await runNative(alert, in: window)
    }

    /// The same, with a completion handler.
    public static func run(_ alert: WispAlert, in window: NSWindow?,
                           completion: @escaping @MainActor (WispAlert.Response) -> Void) {
        Task { @MainActor in completion(await run(alert, in: window)) }
    }

    private static func runNative(_ alert: WispAlert, in window: NSWindow?) async -> WispAlert.Response {
        let native = NSAlert()
        native.messageText = alert.title
        native.informativeText = alert.message ?? ""
        if let image = alert.image { native.icon = image }
        // NSAlert puts its first button on the right: add the main action first.
        let order = alert.actions.indices.sorted { rank(alert.actions[$0].role) < rank(alert.actions[$1].role) }
        for index in order {
            let button = native.addButton(withTitle: alert.actions[index].title)
            button.hasDestructiveAction = alert.actions[index].role == .destructive
        }
        var field: NSTextField?
        var popup: NSPopUpButton?
        if let spec = alert.field {
            let text = NSTextField(string: spec.text)
            text.placeholderString = spec.placeholder
            text.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
            native.accessoryView = text
            native.window.initialFirstResponder = text
            field = text
        } else if let choices = alert.choices {
            let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 220, height: 26), pullsDown: false)
            menu.addItems(withTitles: choices.options)
            menu.selectItem(at: choices.selected)
            native.accessoryView = menu
            popup = menu
        }
        let response: NSApplication.ModalResponse
        if let window {
            response = await native.beginSheetModal(for: window)
        } else {
            response = native.runModal()
        }
        let picked = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        let action = order.indices.contains(picked) ? order[picked] : (alert.actions.firstIndex { $0.role == .cancel } ?? 0)
        return WispAlert.Response(action: action, text: field?.stringValue ?? "",
                                  choice: popup?.indexOfSelectedItem ?? 0)
    }

    private static func rank(_ role: WispAlert.Action.Role) -> Int {
        switch role {
        case .primary, .destructive: 0
        case .normal: 1
        case .cancel: 2
        }
    }
}

/// A window's pending alerts, shown one at a time.
@MainActor
@Observable
final class WispAlertQueue {
    struct Pending: Identifiable {
        let id = UUID()
        let alert: WispAlert
        let finish: @MainActor (WispAlert.Response) -> Void
    }

    private(set) var pending: [Pending] = []

    func enqueue(_ alert: WispAlert, finish: @escaping @MainActor (WispAlert.Response) -> Void) {
        pending.append(Pending(alert: alert, finish: finish))
    }

    func answer(_ id: UUID, with response: WispAlert.Response) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        let item = pending.remove(at: index)
        item.finish(response)
    }
}

/// Registers a window's alert queue and shows its first alert as a Wisp sheet.
struct WispAlertHost: ViewModifier {
    @State private var queue = WispAlertQueue()

    func body(content: Content) -> some View {
        let current = queue.pending.first
        content
            .background(WindowReader { window in WispAlertCenter.register(queue, for: window) })
            .wispSheet(isPresented: Binding(get: { current != nil }, set: { shown in
                // Closed with Escape: the cancel action.
                guard !shown, let current else { return }
                let cancel = current.alert.actions.firstIndex { $0.role == .cancel } ?? current.alert.actions.count - 1
                queue.answer(current.id, with: WispAlert.Response(action: cancel, text: current.alert.field?.text ?? "",
                                                                   choice: current.alert.choices?.selected ?? 0))
            })) {
                if let current {
                    WispAlertView(pending: current) { queue.answer(current.id, with: $0) }
                        .id(current.id)
                }
            }
    }
}

struct WispAlertView: View {
    let pending: WispAlertQueue.Pending
    let answer: (WispAlert.Response) -> Void
    @State private var text = ""
    @State private var choice = 0
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let alert = pending.alert
        WispDialog(alert.title, message: alert.message) {
            if let image = alert.image {
                Image(nsImage: image).resizable().frame(width: 36, height: 36)
            }
        } content: {
            if let field = alert.field {
                TextField(field.placeholder, text: $text)
                    .focused($fieldFocused)
                    .wispField(isFocused: fieldFocused)
                    .onSubmit { finish(primaryIndex) }
            } else if let choices = alert.choices {
                WispMenuPicker("", selection: $choice, options: Array(choices.options.indices), layout: .compact) {
                    choices.options[$0]
                }
            }
        } actions: {
            ForEach(alert.actions.indices, id: \.self) { index in
                let action = alert.actions[index]
                Button(action.title) { finish(index) }
                    .buttonStyle(style(action.role))
                    .modifier(ShortcutForRole(role: action.role))
            }
        }
        .onAppear {
            text = alert.field?.text ?? ""
            choice = alert.choices?.selected ?? 0
            fieldFocused = alert.field != nil
        }
    }

    private var primaryIndex: Int {
        pending.alert.actions.firstIndex { $0.role == .primary || $0.role == .destructive } ?? 0
    }

    private func finish(_ index: Int) {
        answer(WispAlert.Response(action: index, text: text, choice: choice))
    }

    private func style(_ role: WispAlert.Action.Role) -> WispButtonStyle {
        switch role {
        case .primary: .wispPrimary
        case .destructive: .wispDestructive
        default: .wispSecondary
        }
    }
}

private struct ShortcutForRole: ViewModifier {
    let role: WispAlert.Action.Role

    func body(content: Content) -> some View {
        switch role {
        case .primary, .destructive: content.keyboardShortcut(.defaultAction)
        case .cancel: content.keyboardShortcut(.cancelAction)
        case .normal: content
        }
    }
}

/// Reports the window a view is in, once it's in one.
struct WindowReader: NSViewRepresentable {
    let onWindow: @MainActor (NSWindow) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.onWindow = onWindow
    }

    final class ReaderView: NSView {
        var onWindow: @MainActor (NSWindow) -> Void = { _ in }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow(window) }
        }
    }
}
