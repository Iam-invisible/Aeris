import AppKit
import DesignSystem
import SwiftUI
import WebKit

/// "Save password for github.com?" (or "Update…") at the top of the page after a sign-in or sign-up form is
/// sent. A small panel over the tab's top-right corner that doesn't take focus; it goes away when answered,
/// when the tab leaves the window, or after a while.
@MainActor
final class SavePasswordPrompt {
    enum Answer { case save, notNow, never }

    private var panel: NSPanel?
    private var timeout: Task<Void, Never>?
    private weak var webView: WKWebView?

    func show(site: String, username: String, isUpdate: Bool, in webView: WKWebView, answer: @escaping (Answer) -> Void) {
        hide()
        guard let window = webView.window else { return }
        self.webView = webView
        let view = SavePasswordView(site: site, username: username, isUpdate: isUpdate) { [weak self] result in
            self?.hide()
            answer(result)
        }
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        let hosting = NSHostingView(rootView: view)
        panel.contentView = hosting
        let size = hosting.fittingSize
        let topRight = webView.convert(NSPoint(x: webView.bounds.maxX, y: webView.isFlipped ? 0 : webView.bounds.maxY), to: nil)
        let screenPoint = window.convertPoint(toScreen: topRight)
        panel.setFrame(NSRect(x: screenPoint.x - size.width - 14, y: screenPoint.y - size.height - 14,
                              width: size.width, height: size.height), display: true)
        window.addChildWindow(panel, ordered: .above)
        panel.orderFront(nil)
        self.panel = panel
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(45))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    /// Hides the prompt if it belongs to `webView` (or any prompt when nil).
    /// Hides the prompt if it floats over `window` (the window was covered).
    func hide(in window: NSWindow) {
        if panel?.parent === window || webView?.window === window { hide() }
    }

    func hide(for webView: WKWebView? = nil) {
        if let webView, webView !== self.webView { return }
        timeout?.cancel()
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel = nil
    }
}

private struct SavePasswordView: View {
    let site: String
    let username: String
    let isUpdate: Bool
    let answer: (SavePasswordPrompt.Answer) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.tint)
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text(isUpdate ? "Update password for \(site)?" : "Save password for \(site)?")
                        .font(.system(size: 13, weight: .semibold))
                    Text(username.isEmpty ? "No username" : username)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            HStack(spacing: 8) {
                if !isUpdate {
                    Button("Never for This Site") { answer(.never) }
                }
                Spacer(minLength: 12)
                Button("Not Now") { answer(.notNow) }
                    .keyboardShortcut(.cancelAction)
                Button(isUpdate ? "Update" : "Save") { answer(.save) }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            }
            .buttonStyle(.wispSecondary)
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 340)
        .wispSurface(cornerRadius: 14)
        // Its own panel, outside the browser window: Wisp's accent rather than the system's blue.
        .tint(WispPalette.accent)
        .focusEffectDisabled()
    }
}
