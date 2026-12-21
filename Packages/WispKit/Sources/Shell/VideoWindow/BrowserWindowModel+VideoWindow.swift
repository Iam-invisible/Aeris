import AppKit
import BrowserCore
import MediaControls
import WebKit

/// When Wisp's video window opens and closes. One video window at a time across all of Wisp's windows.
///
/// While a tab's page is in the video window, its tab shows a note with "Bring it back" instead of the page,
/// and the tab never sleeps (`sleepCandidates`). The page returns to its tab without reloading.
extension BrowserWindowModel {
    /// Picture in Picture from the menu, "/" or the shortcut, in Wisp's window: floats the selected tab's
    /// video, or brings it back if it's already floating.
    func toggleVideoWindow() {
        guard let tab = selectedTab else { return }
        if videoWindowTabID == tab.id {
            returnVideoWindow(pause: false, select: false)
            return
        }
        Task {
            if await !openVideoWindow(for: tab.id, automatic: false) {
                showPageToolNote("There's no video on this page.")
            }
        }
    }

    /// Moves a tab's page into the video window, its video filling it. `automatic` is the tab you just left
    /// (only a playing video floats, and it comes back when you return). Returns false when there's no video.
    @discardableResult
    func openVideoWindow(for id: UUID, automatic: Bool) async -> Bool {
        guard let tab = tab(id), let webView = liveWebView(for: id) else { return false }
        guard let video = await VideoWindowScript.enter(in: webView, playingOnly: automatic) else { return false }
        // Things may have moved on while the page answered: the tab closed, slept, or you came back to it.
        guard liveWebView(for: id) === webView, !(automatic && isVisible(id)) else {
            await VideoWindowScript.exit(in: webView)
            return false
        }
        for model in Conveniences.shared.windows() where model.videoWindow != nil && model.videoWindowTabID != id {
            model.returnVideoWindow(pause: !(model === self && automatic), select: false)
        }
        if let current = videoWindow, current.tabID == id { return true }
        let controller = VideoWindowController(tabID: id, webView: webView, title: tab.displayTitle,
                                               videoSize: video.size, isAutomatic: automatic,
                                               screen: hostWindow?.screen, motion: motion)
        controller.onClose = { [weak self] in self?.returnVideoWindow(pause: true, select: false) }
        controller.onBackToTab = { [weak self] in self?.returnVideoWindow(pause: false, select: true) }
        videoWindow = controller
        videoWindowTabID = id
        controller.present()
        return true
    }

    /// Puts the video back in its tab's page. `pause` stops it (the window's ✕); `select` shows the tab and
    /// brings its window to the front ("Back to tab").
    func returnVideoWindow(pause: Bool, select: Bool) {
        guard let controller = videoWindow else { return }
        let id = controller.tabID
        let webView = liveWebView(for: id)
        videoWindow = nil
        controller.dismiss()
        // Clearing this re-shows the page in its tab (the card adds the web view back).
        videoWindowTabID = nil
        if select {
            self.select(id)
            hostWindow?.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
        if let webView { Task { await VideoWindowScript.exit(in: webView, pause: pause) } }
    }

    /// The floating tab is being torn down (closed, moved to another Space's profile, or its window closed):
    /// close the window without touching the page.
    func videoWindowWillTearDown(_ id: UUID) {
        guard let controller = videoWindow, controller.tabID == id else { return }
        videoWindow = nil
        videoWindowTabID = nil
        controller.dismiss()
    }

    /// You came back to the tab whose video floated by itself: bring it home.
    func returnAutomaticVideoWindow(ifShowing id: UUID?) {
        guard let id, let controller = videoWindow, controller.tabID == id, controller.isAutomatic else { return }
        returnVideoWindow(pause: false, select: false)
    }
}
