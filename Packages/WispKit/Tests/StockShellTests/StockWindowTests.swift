import AppKit
import BrowserCore
import SwiftUI
import Testing
import WebEngine
@testable import StockShell

@MainActor @Suite struct StockWindowTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_MOD_SCREENSHOTS"] != nil))
    func layoutAndUse() async throws {
        _ = NSApplication.shared
        let path = try #require(ProcessInfo.processInfo.environment["WISP_MOD_TEST_FEED"])
        let output = try #require(ProcessInfo.processInfo.environment["WISP_MOD_SCREENSHOTS"])
        let feed = try ModFeed.load(Data(contentsOf: URL(filePath: path)))
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        let shelf = ModShelf(feed: feed, root: root, defaults: defaults)
        await shelf.start()
        let app = StockApplication(shelf: shelf, libraryURL: nil)
        let model = StockWindow(app: app, profile: .standard, spaceID: nil)
        shelf.windows = { [weak model] in [model].compactMap { $0 } }
        model.newTab()
        let host = NSHostingView(rootView: BrowserView(model: model))
        let window = model.host
        window.setFrameOrigin(NSPoint(x: -4000, y: 0))
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil); window.contentView = nil }
        func render(_ file: String) async throws {
            try await Task.sleep(for: .milliseconds(350))
            host.layoutSubtreeIfNeeded()
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: output).appending(path: file + ".png"))
        }
        try await render("new-tab")
        model.section = .welcome
        try await render("welcome")
        window.appearance = NSAppearance(named: .aqua)
        try await render("welcome-light")
        let notes = try #require(feed.items.first { $0.id == "tool.notes" })
        await shelf.change(notes, .install)
        #expect(!shelf.suggestions.isEmpty)
        model.section = .mods
        try await render("mods")
        await shelf.open(notes, in: model)
        #expect(model.panel?.0 == notes)
        try await render("notes")
        await shelf.change(notes, .remove)
        #expect(model.panel == nil)
        #expect(shelf.suggestions.isEmpty)
    }
}
