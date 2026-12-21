import AppKit
import BrowserCore
import DesignSystem
import MediaControls
import WebEngine
import WebKit

/// What the panic button changed in a window, so the same key can put it back.
struct PanicCover: Equatable {
    let page: PanicPage
    /// Tabs the panic muted (they weren't muted before), unmuted when it ends.
    let mutedTabs: [UUID]
}

extension BrowserWindowModel {
    /// The panic button: hides every tab behind a calm page, or brings them back. Every window at once, through
    /// AppController.
    func togglePanic() {
        if let onTogglePanic { onTogglePanic() } else if panicCover == nil {
            beginPanic(page: settings.settings.panic.page)
        } else {
            endPanic()
        }
    }

    /// Covers the window (sidebar and all) with `page`, mutes every page and closes anything floating. Nothing is
    /// closed or reloaded.
    func beginPanic(page: PanicPage) {
        guard panicCover == nil else { return }
        if commandBar.isPresented { dismissCommandBar() }
        closePeek()
        closeOverview()
        toolsMenu = nil
        if videoWindow != nil { returnVideoWindow(pause: true, select: false) }
        var muted: [UUID] = []
        if TabAudio.isSupported {
            for tab in allTabs where !tab.isMuted {
                guard let webView = liveWebView(for: tab.id) else { continue }
                TabAudio.setMuted(true, in: webView)
                muted.append(tab.id)
            }
        }
        // Keys go to the cover, not a hidden page.
        hostWindow?.makeFirstResponder(nil)
        if let hostWindow { WispWebView.windowCovered(hostWindow) }
        // At once, not animated: the point is that nothing lingers on screen.
        panicCover = PanicCover(page: page, mutedTabs: muted)
    }

    /// Takes the cover away and unmutes what the panic muted.
    func endPanic() {
        guard let cover = panicCover else { return }
        for id in cover.mutedTabs {
            guard let tab = allTabs.first(where: { $0.id == id }), !tab.isMuted,
                  let webView = liveWebView(for: id) else { continue }
            TabAudio.setMuted(false, in: webView)
        }
        withMotion(motion) { panicCover = nil }
        if let webView = selectedController?.webView { hostWindow?.makeFirstResponder(webView) }
    }
}
