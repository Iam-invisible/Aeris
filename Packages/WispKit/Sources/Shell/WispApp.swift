import AppKit
import Shields

/// Entry point called by the app target's main.swift.
public enum WispApp {
    @MainActor
    public static func run(onLaunch: (@MainActor () -> Void)? = nil) {
        // The same executable also runs as the short-lived Shields helper process.
        if ShieldsHelper.runIfRequested() { return }
        let app = NSApplication.shared
        let controller = AppController()
        controller.onLaunch = onLaunch
        app.delegate = controller
        app.setActivationPolicy(.regular)
        // NSApplication holds its delegate weakly.
        withExtendedLifetime(controller) {
            app.run()
        }
    }
}
