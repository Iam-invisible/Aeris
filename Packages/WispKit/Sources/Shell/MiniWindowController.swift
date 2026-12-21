import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

/// A small window for a link opened from another app (like Arc's Little Arc): read it and close it, or
/// "Open in Wisp" to move the page into a tab without reloading. Created only when used.
@MainActor
final class MiniWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let controller: TabWebController
    private let library: Library
    /// Moves the page into a browser window (set by AppController).
    var onOpenInWisp: ((TabWebController) -> Void)?
    /// Asks a browser window to host a popup (sign-in windows and the like).
    var popupHost: ((TabWebController, WKWebViewConfiguration, Bool) -> WKWebView?)?
    var onOpenInNewTab: ((URL) -> Void)?
    var onClose: (() -> Void)?
    private var handedOver = false

    init(url: URL, profile: WebProfile, library: Library, settings: SettingsStore) {
        let tab = BrowserTab(url: url)
        controller = TabWebController(tab: tab, profile: profile)
        self.library = library
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 420, height: 300)
        window.isMovableByWindowBackground = true // drag the top bar to move it
        window.tabbingMode = .disallowed
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        super.init(window: window)
        controller.delegate = self
        window.delegate = self

        let content = NSView()
        // A thin bar: Wisp's progress and tint, but no sheet or tooltip host (they wouldn't fit).
        let bar = NSHostingView(rootView: MiniWindowBar(tab: tab, openInWisp: { [weak self] in self?.openInWisp(nil) })
            .progressViewStyle(.wisp)
            .environment(\.wispLightweight, settings.settings.lightweightMode)
            .environment(\.wispMotion, settings.settings.motion)
            .tint(WispPalette.accent))
        bar.safeAreaRegions = []
        let webView = controller.ensureWebView()
        for view in [bar, webView] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 36),
            webView.topAnchor.constraint(equalTo: bar.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        window.contentView = content
        window.center()
        window.makeFirstResponder(webView)
        observeTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func observeTitle() {
        withObservationTracking {
            window?.title = controller.tab.displayTitle
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.observeTitle() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        if !handedOver { controller.tearDown() }
        onClose?()
    }

    // MARK: Menu actions

    /// ⌘O: the page becomes a tab in the frontmost browser window.
    @objc func openInWisp(_ sender: Any?) {
        guard let onOpenInWisp else { return }
        handedOver = true
        controller.webView?.removeFromSuperview()
        onOpenInWisp(controller)
        close()
    }

    @objc func closeTab(_ sender: Any?) { close() }
    @objc func reloadPage(_ sender: Any?) { controller.reload() }
    @objc func goBackInTab(_ sender: Any?) { controller.goBack() }
    @objc func goForwardInTab(_ sender: Any?) { controller.goForward() }
    @objc func copyPageLink(_ sender: Any?) {
        guard let url = controller.tab.url else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(goBackInTab(_:)): controller.tab.canGoBack
        case #selector(goForwardInTab(_:)): controller.tab.canGoForward
        default: true
        }
    }
}

extension MiniWindowController: TabWebControllerDelegate {
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {
        onOpenInNewTab?(url)
    }

    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView? {
        popupHost?(controller, configuration, inBackground)
    }

    func tabControllerDidRequestClose(_ controller: TabWebController) { close() }
    func tabControllerStateDidChange(_ controller: TabWebController) {}

    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {
        guard !controller.profile.isPrivate else { return }
        library.recordVisit(url: url, title: title, typed: typed)
    }

    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {
        guard !controller.profile.isPrivate else { return }
        library.updateTitle(url: url, title: title)
    }
}

/// The mini window's slim top bar: the site, and "Open in Wisp".
private struct MiniWindowBar: View {
    let tab: BrowserTab
    let openInWisp: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Spacer().frame(width: 70)
            FaviconView(image: tab.favicon, size: 14)
            Text(tab.displayHost ?? tab.displayTitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if tab.isLoading { ProgressView().controlSize(.mini) }
            Spacer()
            Button(action: openInWisp) {
                Label("Open in \(Brand.name)", systemImage: "arrow.up.forward.app")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.wispText)
            .wispHelp("Move this page into a tab (⌘O)")
            .padding(.trailing, 10)
        }
        .frame(maxHeight: .infinity)
        .background(.bar)
    }
}
