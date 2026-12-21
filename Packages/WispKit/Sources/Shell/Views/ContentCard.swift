import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebKit

/// The page area: one page card, or two side by side in split view. While a tab is dragged, the page's
/// left and right edges accept it to make a split.
struct ContentCard: View {
    let model: BrowserWindowModel

    var body: some View {
        if let split = model.store.selectedSplit, let left = model.store.tab(split.left),
           let right = model.store.tab(split.right) {
            SplitContent(model: model, split: split, left: left, right: right)
        } else {
            PageCard(model: model, tab: model.selectedTab, isFocused: true, showsFocus: false)
                .overlay { SplitDropPreview(model: model) }
        }
    }
}

/// Two page cards and a draggable divider. The selected tab is the focused pane; clicking the other one
/// focuses it.
private struct SplitContent: View {
    let model: BrowserWindowModel
    let split: TabSplit
    let left: BrowserTab
    let right: BrowserTab
    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 8
            let usable = max(proxy.size.width - gap, 1)
            let leftWidth = usable * split.fraction
            HStack(spacing: 0) {
                PageCard(model: model, tab: left, isFocused: model.store.selectedID == left.id, showsFocus: true)
                    .frame(width: leftWidth)
                SplitDivider()
                    .frame(width: gap)
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            let start = dragStart ?? split.fraction
                            dragStart = start
                            model.setSplitFraction(start + value.translation.width / usable)
                        }
                        .onEnded { _ in dragStart = nil })
                    .onTapGesture(count: 2) { model.setSplitFraction(0.5) }
                PageCard(model: model, tab: right, isFocused: model.store.selectedID == right.id, showsFocus: true)
            }
        }
        .overlay { SplitDropPreview(model: model) }
    }
}

private struct SplitDivider: View {
    @State private var hovering = false

    var body: some View {
        Capsule()
            .fill(Color.primary.opacity(hovering ? 0.35 : 0.15))
            .frame(width: 3, height: 36)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .wispHelp("Drag to resize, double-click to make equal")
    }
}

/// The rounded card for one page (or the empty new-tab backdrop).
struct PageCard: View {
    @State private var stagedID: UUID?
    let model: BrowserWindowModel
    let tab: BrowserTab?
    let isFocused: Bool
    /// Outline the focused pane (only in split view).
    let showsFocus: Bool
    @Environment(\.wispLightweight) private var lightweight

    var body: some View {
        let borderless = model.isZen || model.settings.settings.borderless
        let shape = RoundedRectangle(cornerRadius: borderless ? 0 : 10, style: .continuous)
        ZStack(alignment: .top) {
            if let tab, model.videoWindowTabID == tab.id {
                VideoWindowNote(model: model)
            } else if let tab, !model.isProtected(tab.url), tab.isSleeping, tab.sleepSnapshotIsStored, tab.sleepSnapshot == nil, stagedID != tab.id {
                // Never wait for the sleep cache's serial queue on the main thread. A missing JPEG still wakes.
                Color.clear.task(id: tab.id) {
                    let bytes = await SleepSnapshotStore.shared.readAsync(for: tab.id)
                    guard !Task.isCancelled, !model.isProtected(tab.url), tab.isSleeping, model.isVisible(tab.id) else { return }
                    tab.sleepSnapshot = bytes
                    stagedID = tab.id
                }
            } else if let tab, tab.url != nil || model.hasLiveWebView(tab) {
                let id = tab.id
                WebContainer(resolve: { model.tab(id).map { model.controller(for: $0).ensureWebView() } },
                             takesFocus: isFocused && !model.commandBar.isPresented && model.peekTab == nil && model.appPage == nil,
                             cornerRadius: borderless ? 0 : 10,
                             onActivate: showsFocus ? { model.select(id) } : nil,
                             dropTarget: model.draggingTabID.map { dragged in
                                 SplitDropTarget(dragged: dragged, model: model)
                             })
                .task(id: id) {
                    stagedID = nil
                    model.pageToolsTabShown(id)
                }
            } else {
                StartPageView(model: model, hostsSearch: tab == nil || isFocused)
            }
            if let tab, !model.isProtected(tab.url), tab.isSleeping || tab.isWaking, let data = tab.sleepSnapshot {
                SleepSnapshotView(data: data)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
            if let tab {
                PageToolsOverlay(model: model, tab: tab, isFocused: isFocused)
            }
            if let tab, tab.isLoading {
                LoadingBar(tab: tab)
                    .transition(.opacity)
            }
            if isFocused, let id = model.storeExtensionID {
                ExtensionStoreChip(model: model, id: id)
                    .padding(.bottom, 18)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if isFocused, model.find.isPresented {
                FindBar(model: model)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .topTrailing)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(shape.fill(Color(nsColor: .textBackgroundColor))
            .wispShadow(radius: 10, y: 3, opacity: borderless ? 0 : 0.09))
        .clipShape(shape)
        // Borderless keeps only the focused pane's outline in split view.
        .overlay(shape.strokeBorder(showsFocus && isFocused ? AnyShapeStyle(WispPalette.accent.opacity(0.7))
                                                            : AnyShapeStyle(Color.primary.opacity(borderless ? 0 : lightweight ? 0.1 : 0.06)),
                                    lineWidth: showsFocus && isFocused ? 2 : 1))
    }
}

/// While a tab is dragged over a page, shows which half it would take in split view.
private struct SplitDropPreview: View {
    let model: BrowserWindowModel

    var body: some View {
        if let side = model.splitDropSide {
            GeometryReader { proxy in
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(WispPalette.accent.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(WispPalette.accent.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                    .overlay {
                        Label("Open side by side", systemImage: side == .left ? "rectangle.lefthalf.filled" : "rectangle.righthalf.filled")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .wispSurface(cornerRadius: 9)
                    }
                    .frame(width: proxy.size.width / 2)
                    .frame(maxWidth: .infinity, alignment: side == .left ? .leading : .trailing)
            }
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }
}

/// Which side of the page a dragged tab would go to.
enum SplitSide: Equatable {
    case left, right
}

/// Receives a tab dropped on a page's edge (handled in AppKit, because the web view sits above SwiftUI's
/// drop targets).
@MainActor
struct SplitDropTarget {
    let dragged: UUID
    let model: BrowserWindowModel

    func hover(_ side: SplitSide?) {
        guard model.splitDropSide != side else { return }
        withMotion(model.motion) { model.splitDropSide = side }
    }

    func drop(_ side: SplitSide) -> Bool {
        model.splitDropSide = nil
        return model.splitDraggedTab(onLeft: side == .left)
    }
}

/// Hosts a `WKWebView`. Web views are swapped as plain subviews, so SwiftUI never re-creates them and
/// switching tabs takes a single frame.
struct WebContainer: NSViewRepresentable {
    let resolve: @MainActor () -> WKWebView?
    let takesFocus: Bool
    /// Matches the card's corners (0 when borderless).
    var cornerRadius: CGFloat = 10
    /// Called on a click inside the page (split panes use it to take focus).
    var onActivate: (() -> Void)? = nil
    var dropTarget: SplitDropTarget? = nil

    func makeNSView(context: Context) -> WebContainerView { WebContainerView() }

    func updateNSView(_ view: WebContainerView, context: Context) {
        view.resolve = resolve
        view.onActivate = onActivate
        if view.layer?.cornerRadius != cornerRadius { view.layer?.cornerRadius = cornerRadius }
        view.setDropTarget(dropTarget)
        guard let webView = resolve() else { return }
        view.show(webView, focus: takesFocus)
    }
}

final class WebContainerView: NSView {
    private weak var current: WKWebView?
    /// The web view this container should show, for handing a page back to it (`handOff`).
    var resolve: (@MainActor () -> WKWebView?)?
    /// Containers in windows, so one that leaves can give its page to the one meant to show it.
    private static let live = NSHashTable<WebContainerView>.weakObjects()
    /// Set for split panes; `AppController`'s click monitor calls it for clicks inside this view.
    var onActivate: (() -> Void)?
    private var dropCatcher: SplitDropCatcherView?

    /// While a tab is dragged, a transparent view over the page takes the drop (instead of the web view,
    /// which would open the tab's link) and reports which half it's over.
    func setDropTarget(_ target: SplitDropTarget?) {
        if let target {
            if dropCatcher == nil {
                let catcher = SplitDropCatcherView(frame: bounds)
                catcher.autoresizingMask = [.width, .height]
                addSubview(catcher, positioned: .above, relativeTo: nil)
                dropCatcher = catcher
            }
            dropCatcher?.target = target
        } else if let catcher = dropCatcher {
            catcher.target?.hover(nil)
            catcher.removeFromSuperview()
            dropCatcher = nil
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        current?.frame = bounds
    }

    /// SwiftUI is about to drop this view (e.g. switching to an empty Space): let go of focus first.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { resignFocus(of: current) }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            Self.live.add(self)
        } else {
            Self.live.remove(self)
            if let webView = current, webView.superview === self { handOff(webView) }
        }
    }

    /// Left the window still holding a page: give it to a container in a window that's meant to show it.
    ///
    /// Why: changing the tab layout builds a new page container while the old one is still on its way out, and an
    /// update to the old one can take the web view back (see `show`). The page then left the window with it and
    /// stayed blank until another tab was picked, since nothing changed to update the new container.
    private func handOff(_ webView: WKWebView) {
        Task { @MainActor in
            // Only if nobody has shown it in the meantime.
            guard webView.window == nil else { return }
            for container in Self.live.allObjects where container.window != nil && container.resolve?() === webView {
                container.show(webView, focus: false)
                return
            }
        }
    }

    /// A web view that leaves the window while one of its fields has focus keeps macOS's secure input on
    /// (after a password field) until it comes back, which blocks other apps' keyboard features. So the
    /// window takes focus back before the web view goes.
    private func resignFocus(of webView: WKWebView?) {
        guard let webView, let window, let responder = window.firstResponder as? NSView,
              responder === webView || responder.isDescendant(of: webView) else { return }
        window.makeFirstResponder(nil)
    }

    func show(_ webView: WKWebView, focus: Bool) {
        // Also when it's ours but was lent out (Wisp's video window) and came back.
        if webView !== current || webView.superview !== self {
            // In split view a swap moves each pane's web view into the other container. The one we showed may
            // already belong to the other pane, so only let go of it if it's still ours.
            if let current, current.superview === self {
                resignFocus(of: current)
                current.removeFromSuperview()
            }
            addSubview(webView, positioned: .below, relativeTo: dropCatcher)
            current = webView
            needsLayout = true
        }
        if focus, let window, window.firstResponder === window || !(window.firstResponder is NSTextView) {
            window.makeFirstResponder(webView)
        }
    }
}

/// The drop zone for making a split: accepts the dragged tab and tells which half of the page it's over.
final class SplitDropCatcherView: NSView {
    var target: SplitDropTarget?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.URL, .string, .fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func side(for sender: NSDraggingInfo) -> SplitSide {
        convert(sender.draggingLocation, from: nil).x < bounds.midX ? .left : .right
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let target else { return [] }
        let side = side(for: sender)
        MainActor.assumeIsolated { target.hover(side) }
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        guard let target else { return }
        MainActor.assumeIsolated { target.hover(nil) }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let target else { return false }
        let side = side(for: sender)
        return MainActor.assumeIsolated { target.drop(side) }
    }
}

/// The page as it looked before the tab slept, shown instantly while the real page reloads underneath.
/// Clicks pass through to the web view.
struct SleepSnapshotView: View {
    let data: Data

    var body: some View {
        if let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.medium)
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .allowsHitTesting(false)
        }
    }
}

/// Thin progress line along the top of the page.
/// Reads the progress itself, so WebKit's frequent progress updates redraw only this bar, not the page card.
struct LoadingBar: View {
    let tab: BrowserTab
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let progress = tab.estimatedProgress
        GeometryReader { proxy in
            Capsule()
                .fill(.tint)
                .frame(width: max(proxy.size.width * progress, 24), height: 2)
                .animation(motion == .off ? nil : .easeOut(duration: 0.25), value: progress)
        }
        .frame(height: 2)
        .allowsHitTesting(false)
    }
}

/// Find-in-page (⌘F). Return = next, Shift-Return = previous, Escape closes.
struct FindBar: View {
    let model: BrowserWindowModel

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.system(size: 12))
            CommandTextField(
                text: model.find.query,
                placeholder: "Find on page",
                fontSize: 13,
                onChange: { text, _ in model.find.query = text; model.findNext() },
                onMove: { model.findNext(backward: $0 < 0) },
                onSubmit: { shift in model.findNext(backward: shift) },
                onCancel: { model.closeFind() }
            )
            .frame(width: 180)
            if model.find.notFound {
                Text("Not found").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            IconButton("chevron.up", help: model.settings.shortcuts.hint("Previous", for: .findPrevious), size: 22) { model.findNext(backward: true) }
            IconButton("chevron.down", help: model.settings.shortcuts.hint("Next", for: .findNext), size: 22) { model.findNext() }
            IconButton("xmark", help: "Close", size: 22) { model.closeFind() }
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .wispSurface(cornerRadius: 10)
        .wispShadow(radius: 10, y: 3)
    }
}
