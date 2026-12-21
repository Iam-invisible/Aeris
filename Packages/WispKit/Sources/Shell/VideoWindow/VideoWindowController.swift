import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebKit

/// Wisp's video window: a small floating window, above other apps and on every desktop, that holds a tab's
/// own page while its video player fills it. Made when a video floats and gone when it goes back.
///
/// Why move the page instead of using macOS's picture in picture: the site's own controls, captions and menus keep
/// working, the window looks like Wisp, and the video returns to its tab without reloading. The page script that
/// pins the player is `VideoWindowScript`; `BrowserWindowModel+VideoWindow` decides when to open and close it.
@MainActor
final class VideoWindowController: NSWindowController, NSWindowDelegate {
    let tabID: UUID
    /// It opened by itself when you switched away from the tab, so it goes back when you return.
    let isAutomatic: Bool
    /// ✕ or ⌘W: the video stops and goes back to its tab.
    var onClose: (() -> Void)?
    /// "Back to tab": the video keeps playing in its tab, which comes to the front.
    var onBackToTab: (() -> Void)?
    private let content: VideoWindowContentView
    /// Set once the window is closing on Wisp's own request, so `windowWillClose` doesn't ask again.
    private var isDismissing = false

    private static let savedFrameKey = "VideoWindowFrame"

    init(tabID: UUID, webView: WKWebView, title: String, videoSize: CGSize?, isAutomatic: Bool,
         screen: NSScreen?, motion: MotionPreset) {
        self.tabID = tabID
        self.isAutomatic = isAutomatic
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let saved = UserDefaults.standard.string(forKey: Self.savedFrameKey).map(NSRectFromString)
        let frame = VideoWindowLayout.frame(video: videoSize, visibleFrame: visible, saved: saved)

        let panel = VideoPanel(contentRect: frame,
                               styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                               backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.titlebarSeparatorStyle = .none
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.title = title
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.tabbingMode = .disallowed
        panel.backgroundColor = .black
        panel.animationBehavior = .utilityWindow
        panel.contentAspectRatio = NSSize(width: VideoWindowLayout.aspect(of: videoSize), height: 1)
        panel.minSize = NSSize(width: min(VideoWindowLayout.minWidth, frame.width), height: min(120, frame.height))
        panel.setFrame(frame, display: false)

        content = VideoWindowContentView(frame: CGRect(origin: .zero, size: frame.size), motion: motion)
        super.init(window: panel)
        panel.delegate = self
        panel.contentView = content
        content.show(webView, close: { [weak self] in self?.onClose?() },
                     backToTab: { [weak self] in self?.onBackToTab?() })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Shows the window without taking the keyboard from the app you're in.
    func present() {
        window?.orderFrontRegardless()
    }

    /// Lets go of the page (it goes back to its tab, or is being torn down) and closes the window.
    func dismiss() {
        guard !isDismissing else { return }
        isDismissing = true
        if let frame = window?.frame { UserDefaults.standard.set(NSStringFromRect(frame), forKey: Self.savedFrameKey) }
        content.releaseWebView()
        close()
    }

    func windowWillClose(_ notification: Notification) {
        guard !isDismissing else { return }
        onClose?() // ⌘W in the window: same as its ✕
    }

    func windowDidBecomeKey(_ notification: Notification) {
        content.focusWebView() // Space and arrow keys go to the site's player
    }
}

/// The floating panel. It can take the keyboard (for the site's player) without making Wisp the active app.
private final class VideoPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The page fills the window; a small pill of Wisp's controls fades in at the top middle while the pointer is over it.
/// It stays small and in the middle so it never covers the site's own buttons, which sit in the corners and along
/// the bottom (YouTube's, and WebKit's built-in video controls).
private final class VideoWindowContentView: NSView {
    private weak var webView: WKWebView?
    private var controls: VideoControlsHost?
    private let motion: MotionPreset
    private static let topInset: CGFloat = 8

    init(frame: CGRect, motion: MotionPreset) {
        self.motion = motion
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ webView: WKWebView, close: @escaping () -> Void, backToTab: @escaping () -> Void) {
        webView.removeFromSuperview()
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
        self.webView = webView
        let host = VideoControlsHost(rootView: VideoWindowControls(close: close, backToTab: backToTab))
        // The window's (invisible) title bar would otherwise push the pill's contents down.
        host.safeAreaRegions = []
        let size = host.fittingSize
        host.frame = CGRect(x: ((bounds.width - size.width) / 2).rounded(),
                            y: bounds.height - Self.topInset - size.height,
                            width: size.width, height: size.height)
        host.autoresizingMask = [.minXMargin, .maxXMargin, .minYMargin]
        host.alphaValue = 0
        addSubview(host, positioned: .above, relativeTo: webView)
        controls = host
    }

    /// Hands the web view back: out of this window, sized for wherever it goes next.
    func releaseWebView() {
        guard let webView, webView.superview === self else { return }
        if window?.firstResponder === webView || (window?.firstResponder as? NSView)?.isDescendant(of: webView) == true {
            window?.makeFirstResponder(nil)
        }
        webView.removeFromSuperview()
        webView.autoresizingMask = []
    }

    func focusWebView() {
        if let webView, webView.superview === self { window?.makeFirstResponder(webView) }
    }

    override func mouseEntered(with event: NSEvent) { setControlsShown(true) }
    override func mouseExited(with event: NSEvent) { setControlsShown(false) }

    private func setControlsShown(_ shown: Bool) {
        guard let controls else { return }
        if motion == .off || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            controls.alphaValue = shown ? 1 : 0
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = shown ? 0.15 : 0.3
                controls.animator().alphaValue = shown ? 1 : 0
            }
        }
    }
}

/// The controls pill. Takes clicks only while it's showing, so the page under it works the rest of the time.
private final class VideoControlsHost: NSHostingView<VideoWindowControls> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        alphaValue < 0.5 ? nil : super.hitTest(point)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// ✕ and back to the tab, in one small dark pill; drag the pill to move the window.
private struct VideoWindowControls: View {
    let close: () -> Void
    let backToTab: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VideoWindowButton(symbol: "xmark", help: "Close", action: close)
            VideoWindowButton(symbol: "pip.exit", help: "Back to tab", action: backToTab)
        }
        .padding(2)
        // A dark wash under the surface keeps the white icons readable over a bright picture.
        .background(Capsule().fill(Color.black.opacity(0.35)))
        .wispSurface(in: Capsule())
        .contentShape(Capsule())
        .gesture(WindowDragGesture())
        .environment(\.colorScheme, .dark)
        .fixedSize()
        .ignoresSafeArea()
    }
}

/// One icon in the pill, with a soft round highlight on hover.
private struct VideoWindowButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(hovering ? 1 : 0.85))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.16 : 0)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}
