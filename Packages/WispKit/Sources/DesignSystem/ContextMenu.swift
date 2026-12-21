import AppKit
import SwiftUI

// Wisp's right-click menus: a Wisp menu card at the pointer instead of macOS's menu.

public extension View {
    /// Shows `items` in a Wisp menu card where this view is right-clicked (or Control-clicked), in place of
    /// `.contextMenu`. Use `Button`s, `Toggle`s, `WispSubmenu`s and `WispMenuDivider`s, as in a `Menu`. VoiceOver's
    /// "show menu" opens it too. The window's root needs `.wispControls()`.
    func wispContextMenu<Items: View>(@ViewBuilder _ items: @escaping () -> Items) -> some View {
        modifier(WispContextMenuModifier(items: items))
    }

    /// The same, for menus built as `WispMenuItem`s. It opens through the window (`WispMenuCenter`), so it works
    /// inside a `List` too, whose rows don't pass Wisp pop-ups up to the window.
    func wispContextMenu(items: @escaping @MainActor () -> [WispMenuItem]) -> some View {
        background(RightClickCatcher { click in
            guard let window = click.window else { return }
            WispMenuCenter.show(items(), at: click.windowPoint, in: window)
        })
    }
}

struct WispContextMenuModifier<Items: View>: ViewModifier {
    let items: () -> Items
    @State private var point: CGPoint?

    func body(content: Content) -> some View {
        let binding = $point
        let items = items
        content
            .background(RightClickCatcher { binding.wrappedValue = $0.point })
            .wispPopover(isPresented: Binding(get: { point != nil }, set: { if !$0 { point = nil } }),
                         placement: .at(point ?? .zero)) {
                WispMenuCard(dismiss: WispMenuDismissAction { binding.wrappedValue = nil }) { items() }
            }
            .accessibilityAction(.showMenu) { point = CGPoint(x: 12, y: 12) }
    }
}

/// Reports right-clicks and Control-clicks that land on the content, and where they landed.
///
/// Why a watcher and not a view that takes the click: SwiftUI treats any AppKit view laid over its content as
/// covering it, even one whose `hitTest` passes left-clicks on. A catcher over a tab row stopped the row's own
/// click and hover (so its ✕ never showed). So the catcher's view sits behind the content, takes no events at all,
/// and one app-wide watcher hands each right-click to the innermost catcher under the pointer.
struct RightClickCatcher: View {
    struct Click {
        /// In the catcher's (the content's) coordinates, from the top left.
        let point: CGPoint
        let windowPoint: CGPoint
        weak var window: NSWindow?
    }

    let onRightClick: @MainActor (Click) -> Void

    var body: some View {
        CatcherRepresentable(onRightClick: onRightClick).allowsHitTesting(false)
    }

    private struct CatcherRepresentable: NSViewRepresentable {
        let onRightClick: @MainActor (Click) -> Void

        func makeNSView(context: Context) -> CatcherView {
            let view = CatcherView()
            view.onRightClick = onRightClick
            return view
        }

        func updateNSView(_ view: CatcherView, context: Context) {
            view.onRightClick = onRightClick
        }
    }

    final class CatcherView: NSView {
        var onRightClick: @MainActor (Click) -> Void = { _ in }

        /// Every catcher in a window, and the one watcher they share (installed with the first catcher).
        private static let catchers = NSHashTable<CatcherView>.weakObjects()
        private static var monitor: Any?

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                Self.catchers.remove(self)
            } else {
                Self.catchers.add(self)
                Self.installMonitor()
            }
        }

        private static func installMonitor() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { event in
                // Local monitors run on the main thread. The click goes on to whatever is under it either way.
                MainActor.assumeIsolated { handle(event) }
                return event
            }
        }

        private static func handle(_ event: NSEvent) {
            guard event.type == .rightMouseDown || event.modifierFlags.contains(.control),
                  let window = event.window else { return }
            // The innermost catcher (the smallest one) under the pointer. Both checks are needed: `visibleRect` leaves
            // out rows scrolled out of sight, but for views SwiftUI hosts it can reach far past the view's own bounds.
            let hits = catchers.allObjects.filter { view in
                let point = view.convert(event.locationInWindow, from: nil)
                return view.window === window && !view.isHiddenOrHasHiddenAncestor
                    && view.bounds.contains(point) && view.visibleRect.contains(point)
            }
            hits.min { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }?.report(event)
        }

        private func report(_ event: NSEvent) {
            let click = Click(point: convert(event.locationInWindow, from: nil), windowPoint: event.locationInWindow,
                              window: window)
            let onRightClick = onRightClick
            // After the open card (if any) has handled this click as one outside it.
            DispatchQueue.main.async { onRightClick(click) }
        }
    }
}

// MARK: - Menus from AppKit code

/// One row of a menu built in code (the page's right-click menu, a page's drop-down list), shown by
/// `WispMenuCenter`.
public struct WispMenuItem: Identifiable {
    public enum Kind {
        case action(@MainActor () -> Void)
        case submenu([WispMenuItem])
        case separator
        case header
    }

    public let id = UUID()
    public var title: String
    public var systemImage: String?
    public var image: NSImage?
    public var isEnabled: Bool
    public var isChecked: Bool
    public var isDestructive: Bool
    public var kind: Kind

    public init(_ title: String, systemImage: String? = nil, image: NSImage? = nil, isEnabled: Bool = true,
                isChecked: Bool = false, isDestructive: Bool = false, kind: Kind) {
        self.title = title
        self.systemImage = systemImage
        self.image = image
        self.isEnabled = isEnabled
        self.isChecked = isChecked
        self.isDestructive = isDestructive
        self.kind = kind
    }

    public static func action(_ title: String, systemImage: String? = nil, isEnabled: Bool = true,
                              isChecked: Bool = false, isDestructive: Bool = false,
                              _ action: @escaping @MainActor () -> Void) -> WispMenuItem {
        WispMenuItem(title, systemImage: systemImage, isEnabled: isEnabled, isChecked: isChecked,
                     isDestructive: isDestructive, kind: .action(action))
    }

    public static func submenu(_ title: String, systemImage: String? = nil, _ items: [WispMenuItem]) -> WispMenuItem {
        WispMenuItem(title, systemImage: systemImage, isEnabled: !items.isEmpty, kind: .submenu(items))
    }

    public static var separator: WispMenuItem { WispMenuItem("", kind: .separator) }

    public static func header(_ title: String) -> WispMenuItem { WispMenuItem(title, kind: .header) }

    var isSeparator: Bool { if case .separator = kind { true } else { false } }

    /// Drops separators at the ends and doubled ones.
    public static func tidy(_ items: [WispMenuItem]) -> [WispMenuItem] {
        var out: [WispMenuItem] = []
        for item in items {
            if item.isSeparator, out.isEmpty || out.last?.isSeparator == true { continue }
            out.append(item)
        }
        while out.last?.isSeparator == true { out.removeLast() }
        return out
    }
}

/// Shows a menu built in code as a Wisp menu card in a window, at a point, like `WispAlertCenter` does for
/// alerts. A window without Wisp's host (`.wispControls()`) gets the same menu as macOS's.
@MainActor
public enum WispMenuCenter {
    private struct WeakQueue { weak var queue: WispMenuQueue? }
    private static var queues: [ObjectIdentifier: WeakQueue] = [:]

    static func register(_ queue: WispMenuQueue, for window: NSWindow) {
        queues = queues.filter { $0.value.queue != nil }
        queues[ObjectIdentifier(window)] = WeakQueue(queue: queue)
    }

    /// Opens `items` with the card's top-left corner at `point` (window coordinates, as AppKit gives them).
    /// `onClose` runs once when it closes; its argument says whether an item was chosen.
    public static func show(_ items: [WispMenuItem], at point: CGPoint, in window: NSWindow,
                            onClose: (@MainActor (Bool) -> Void)? = nil) {
        let items = WispMenuItem.tidy(items)
        guard !items.isEmpty else { onClose?(false); return }
        if let queue = queues[ObjectIdentifier(window)]?.queue, let local = queue.localPoint(fromWindow: point) {
            queue.open(items, at: local, onClose: onClose)
        } else {
            showNative(items, at: point, in: window, onClose: onClose)
        }
    }

    private static func showNative(_ items: [WispMenuItem], at point: CGPoint, in window: NSWindow,
                                   onClose: (@MainActor (Bool) -> Void)?) {
        final class Flag { var picked = false }
        let flag = Flag()
        let menu = NativeMenu.make(items) { flag.picked = true }
        menu.popUp(positioning: nil, at: point, in: window.contentView)
        // popUp returns when the menu closes; the chosen item's action runs just before.
        onClose?(flag.picked)
    }
}

/// Builds macOS's menu from Wisp menu items (the fallback in a window without Wisp's host).
@MainActor
enum NativeMenu {
    @MainActor
    final class Target: NSObject {
        let run: @MainActor () -> Void
        init(_ run: @escaping @MainActor () -> Void) { self.run = run }
        // AppKit sends menu actions on the main thread.
        @objc func perform(_ sender: Any?) { run() }
    }

    static func make(_ items: [WispMenuItem], picked: @escaping @MainActor () -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in items {
            switch item.kind {
            case .separator:
                menu.addItem(.separator())
            case .header:
                menu.addItem(NSMenuItem.sectionHeader(title: item.title))
            case .submenu(let children):
                let row = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
                row.submenu = make(children, picked: picked)
                menu.addItem(row)
            case .action(let action):
                let target = Target { picked(); action() }
                let row = NSMenuItem(title: item.title, action: #selector(Target.perform(_:)), keyEquivalent: "")
                row.target = target
                row.representedObject = target
                row.isEnabled = item.isEnabled
                row.state = item.isChecked ? .on : .off
                row.image = item.image ?? item.systemImage.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
                menu.addItem(row)
            }
        }
        return menu
    }
}

/// A window's open code-built menu, if any.
@MainActor
@Observable
final class WispMenuQueue {
    struct Request: Identifiable {
        let id = UUID()
        let items: [WispMenuItem]
        let point: CGPoint
        let onClose: (@MainActor (Bool) -> Void)?
    }

    private(set) var current: Request?
    private var picked = false
    @ObservationIgnored weak var anchorView: NSView?

    func localPoint(fromWindow point: CGPoint) -> CGPoint? {
        guard let anchorView, anchorView.window != nil else { return nil }
        return anchorView.convert(point, from: nil)
    }

    func open(_ items: [WispMenuItem], at point: CGPoint, onClose: (@MainActor (Bool) -> Void)?) {
        close()
        picked = false
        current = Request(items: items, point: point, onClose: onClose)
    }

    func choose(_ action: @escaping @MainActor () -> Void) {
        picked = true
        close()
        action()
    }

    func close() {
        guard let request = current else { return }
        current = nil
        let picked = picked
        self.picked = false
        request.onClose?(picked)
    }
}

/// Hosts the window's code-built menus (part of `.wispControls()`).
struct WispMenuHost: ViewModifier {
    @State private var queue = WispMenuQueue()

    func body(content: Content) -> some View {
        let queue = queue
        content
            .overlay {
                MenuAnchorView { view in
                    queue.anchorView = view
                    if let window = view.window { WispMenuCenter.register(queue, for: window) }
                }
                .allowsHitTesting(false)
                .wispPopover(isPresented: Binding(get: { queue.current != nil }, set: { if !$0 { queue.close() } }),
                             placement: .at(queue.current?.point ?? .zero)) {
                    if let request = queue.current {
                        WispItemsMenu(items: request.items) { queue.choose($0) }
                            .id(request.id)
                    }
                }
            }
    }
}

/// A plain flipped view covering the host, used to turn window points into the host's coordinates.
private struct MenuAnchorView: NSViewRepresentable {
    let onWindow: @MainActor (NSView) -> Void

    func makeNSView(context: Context) -> AnchorNSView {
        let view = AnchorNSView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ view: AnchorNSView, context: Context) {
        view.onWindow = onWindow
    }

    final class AnchorNSView: NSView {
        var onWindow: @MainActor (NSView) -> Void = { _ in }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { onWindow(self) }
        }
    }
}

/// A code-built menu in a Wisp card: rows, check marks, headers, lines and submenus that open in place.
/// Keyboard: ↑/↓ move, → or Return opens a submenu, ← closes it, Return or Space chooses, typing jumps to a row.
struct WispItemsMenu: View {
    let items: [WispMenuItem]
    let choose: (@escaping @MainActor () -> Void) -> Void
    @State private var expanded: Set<UUID> = []
    @State private var highlighted: UUID?
    @State private var typed = ""
    @State private var typedAt = Date.distantPast
    @FocusState private var focused: Bool
    @Environment(\.wispMotion) private var motion

    private struct Row: Identifiable {
        let item: WispMenuItem
        let depth: Int
        var id: UUID { item.id }
    }

    private var rows: [Row] {
        var out: [Row] = []
        func add(_ items: [WispMenuItem], depth: Int) {
            for item in items {
                out.append(Row(item: item, depth: depth))
                if case .submenu(let children) = item.kind, expanded.contains(item.id) { add(children, depth: depth + 1) }
            }
        }
        add(items, depth: 0)
        return out
    }

    private var showsChecks: Bool {
        func any(_ items: [WispMenuItem]) -> Bool {
            items.contains { item in
                if item.isChecked { return true }
                if case .submenu(let children) = item.kind { return any(children) }
                return false
            }
        }
        return any(items)
    }

    var body: some View {
        let rows = rows
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(rows) { row in
                        rowView(row).id(row.id)
                    }
                }
                .padding(5)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            .frame(minWidth: 200, maxWidth: 360, maxHeight: 460, alignment: .leading)
            .fixedSize(horizontal: true, vertical: true)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onAppear {
                highlighted = items.first { $0.isChecked }?.id
                focused = true
                if let highlighted { proxy.scrollTo(highlighted, anchor: .center) }
            }
            .onChange(of: highlighted) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onKeyPress(.downArrow) { move(1); return .handled }
            .onKeyPress(.upArrow) { move(-1); return .handled }
            .onKeyPress(.rightArrow) { setExpanded(true) }
            .onKeyPress(.leftArrow) { setExpanded(false) }
            .onKeyPress(.return) { activateHighlighted() }
            .onKeyPress(.space) { activateHighlighted() }
            .onKeyPress(characters: .alphanumerics) { press in typeSelect(press.characters) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Menu")
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        let item = row.item
        let indent = CGFloat(row.depth) * 14
        switch item.kind {
        case .separator:
            WispMenuDivider().padding(.leading, indent)
        case .header:
            WispMenuHeader(item.title).padding(.leading, indent)
        case .action, .submenu:
            ItemRow(item: item, isHighlighted: highlighted == item.id, showsCheck: showsChecks,
                    isExpanded: expanded.contains(item.id)) { activate(item) }
                .padding(.leading, indent)
                .onHover { inside in if inside, item.isEnabled { highlighted = item.id } }
        }
    }

    private struct ItemRow: View {
        let item: WispMenuItem
        let isHighlighted: Bool
        let showsCheck: Bool
        let isExpanded: Bool
        let activate: () -> Void

        var body: some View {
            let lit = isHighlighted && item.isEnabled
            Button(action: activate) {
                HStack(spacing: 8) {
                    if showsCheck {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .opacity(item.isChecked ? 1 : 0)
                            .frame(width: 12)
                            .accessibilityHidden(true)
                    }
                    if let image = item.image {
                        Image(nsImage: image).renderingMode(image.isTemplate ? .template : .original)
                            .resizable().scaledToFit().frame(width: 15, height: 15)
                            .accessibilityHidden(true)
                    } else if let symbol = item.systemImage {
                        Image(systemName: symbol).font(.system(size: 12)).frame(width: 16).accessibilityHidden(true)
                    }
                    Text(item.title).lineLimit(1)
                    Spacer(minLength: 12)
                    if case .submenu = item.kind {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .opacity(0.6)
                            .accessibilityHidden(true)
                    }
                }
                .font(.system(size: 13))
                .padding(.horizontal, 8)
                .frame(minHeight: 26)
                .foregroundStyle(lit ? AnyShapeStyle(Color.white)
                                 : item.isDestructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(Color.primary))
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(lit ? AnyShapeStyle(item.isDestructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                              : AnyShapeStyle(Color.clear)))
                .opacity(item.isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!item.isEnabled)
            .accessibilityAddTraits(item.isChecked ? .isSelected : [])
            .accessibilityValue(submenuValue)
        }

        private var submenuValue: String {
            if case .submenu = item.kind { return isExpanded ? "Expanded" : "Collapsed" }
            return ""
        }
    }

    private func activate(_ item: WispMenuItem) {
        guard item.isEnabled else { return }
        switch item.kind {
        case .action(let action):
            choose(action)
        case .submenu:
            withMotion(motion) {
                if expanded.contains(item.id) { expanded.remove(item.id) } else { expanded.insert(item.id) }
            }
        case .separator, .header:
            break
        }
    }

    private var selectable: [WispMenuItem] {
        rows.map(\.item).filter { item in
            guard item.isEnabled else { return false }
            switch item.kind {
            case .action, .submenu: return true
            case .separator, .header: return false
            }
        }
    }

    private func move(_ delta: Int) {
        let list = selectable
        guard !list.isEmpty else { return }
        let current = highlighted.flatMap { id in list.firstIndex { $0.id == id } } ?? (delta > 0 ? -1 : list.count)
        highlighted = list[min(max(current + delta, 0), list.count - 1)].id
    }

    private func setExpanded(_ open: Bool) -> KeyPress.Result {
        guard let id = highlighted, let item = rows.first(where: { $0.id == id })?.item,
              case .submenu = item.kind, expanded.contains(id) != open else { return .ignored }
        withMotion(motion) { if open { expanded.insert(id) } else { expanded.remove(id) } }
        return .handled
    }

    private func activateHighlighted() -> KeyPress.Result {
        guard let id = highlighted, let item = rows.first(where: { $0.id == id })?.item else { return .ignored }
        activate(item)
        return .handled
    }

    /// Jumps to the next row starting with what was typed (letters typed within a second add up).
    private func typeSelect(_ characters: String) -> KeyPress.Result {
        let now = Date()
        typed = now.timeIntervalSince(typedAt) < 1 ? typed + characters : characters
        typedAt = now
        let needle = typed.lowercased()
        let list = selectable
        guard let match = list.first(where: { $0.title.lowercased().hasPrefix(needle) }) else { return .ignored }
        highlighted = match.id
        return .handled
    }
}
