import AppKit
import BrowserCore
import Extensions
import SwiftUI
import Testing
@testable import Shell

/// Scratch: draws every setup step off-screen to PNGs (path in WISP_SNAP_DIR), to check layout.
@MainActor @Suite struct SetupSnapshots {
    @Test func everyStep() async throws {
        guard let dir = ProcessInfo.processInfo.environment["WISP_SNAP_DIR"] else { return }
        _ = NSApplication.shared
        let defaults = UserDefaults(suiteName: "wisp.snap.\(UUID().uuidString)")!
        let settings = SettingsStore(defaults: defaults)
        let root = FileManager.default.temporaryDirectory.appending(path: "wisp-snap-ext-\(UUID().uuidString)")
        let importer = BrowserImportModel(library: Library(), settings: settings,
                                          extensions: ExtensionsService(root: root, persistent: false),
                                          targetWindow: { fatalError() })
        for scheme in ["light", "dark"] {
            settings.update { $0.appearance = scheme == "light" ? .light : .dark; $0.motion = .off }
            let model = OnboardingModel(settings: settings, importer: importer, isRerun: true,
                                        passwords: { fatalError() }, deleteSpace: { _ in }, finish: { _ in })
            for step in OnboardingStep.allCases where step != .welcome && step != .passwords {
                model.go(to: step)
                let window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 880, height: 600),
                                      styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: scheme == "light" ? .aqua : .darkAqua)
                let host = NSHostingView(rootView: OnboardingView(model: model))
                window.contentView = host
                window.orderFrontRegardless()
                try await Task.sleep(for: .milliseconds(500))
                host.layoutSubtreeIfNeeded()
                let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
                host.cacheDisplay(in: host.bounds, to: rep)
                let url = URL(fileURLWithPath: dir).appending(path: "\(scheme)-\(String(format: "%02d", step.rawValue))-\(step).png")
                try rep.representation(using: .png, properties: [:])!.write(to: url)
                window.orderOut(nil)
            }
        }
    }
}
