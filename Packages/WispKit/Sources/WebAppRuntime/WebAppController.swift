import AppKit
import BrowserCore
import WebKit

/// One web app's process: its menus, its window, and its Dock badge.
@MainActor
final class WebAppController: NSObject, NSApplicationDelegate {
    private let name: String
    private let startURL: URL?
    private var window: WebAppWindowController?

    init(name: String, startURL: URL?) {
        self.name = name
        self.startURL = startURL
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = WebAppMenu.make(name: name)
        guard let startURL, ["http", "https"].contains(startURL.scheme?.lowercased()) else {
            let alert = NSAlert()
            alert.messageText = "This web app is missing its website"
            alert.informativeText = "Make it again from \(Brand.name): open the site and choose File ▸ Make Web App."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        let controller = WebAppWindowController(name: name, startURL: startURL)
        window = controller
        controller.showWindow(nil)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Clicking the Dock icon with the window closed opens it again.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { window?.showWindow(nil) }
        return true
    }

    // MARK: Menu actions (first responder chain ends here)

    @objc func openInWisp(_ sender: Any?) {
        guard let url = window?.webView.url else { return }
        WebAppLinks.openInBrowser(url)
    }

    @objc func goHome(_ sender: Any?) {
        guard let startURL else { return }
        window?.showWindow(nil)
        window?.webView.load(URLRequest(url: startURL))
    }
}
