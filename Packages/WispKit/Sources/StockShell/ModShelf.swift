import AppKit
import BrowserCore
import WebKit

/// One inventory shared by all windows. Disabled is a preference, installed is a verified file.
@MainActor @Observable
final class ModShelf {
    let files: ModFiles
    let items: [StoreListing]
    private(set) var installed = Set<String>()
    private(set) var outdated = Set<String>()
    private(set) var busy = Set<String>()
    private(set) var ready = false
    private var disabled = Set<String>()
    var problem: String?
    var windows: () -> [StockWindow] = { [] }
    let effects = ModEffects()
    let blocking = RuleService()
    private let defaults: UserDefaults
    private let key = "wisp.disabledPackages"

    init(feed: ModFeed, root: URL, defaults: UserDefaults = .standard) {
        files = ModFiles(root: root, feed: feed)
        self.defaults = defaults
        items = feed.items
        disabled = Set(defaults.stringArray(forKey: key) ?? [])
    }

    var suggestions: [StoreListing] { StoreListing.recommendations(in: items, installed: installed) }
    func active(_ item: StoreListing) -> Bool { installed.contains(item.id) && !disabled.contains(item.id) }
    var activeTools: [StoreListing] { items.filter { active($0) && [.action, .native].contains($0.kind) } }
    var pages: [WKWebView] { windows().filter { !$0.profile.isPrivate }.flatMap { $0.tabs.compactMap(\.webView) } }

    func start() async {
        defer { ready = true }
        do {
            (installed, outdated) = try await files.inventory()
            for item in items where active(item) && item.kind != .native && item.kind != .action {
                do { try await enable(item) }
                catch { disabled.insert(item.id); problem = error.localizedDescription }
            }
        } catch { problem = error.localizedDescription }
    }

    enum Change { case install, enable, pause, remove }

    func change(_ item: StoreListing, _ action: Change) async {
        guard ready, busy.insert(item.id).inserted else { return }
        defer {
            defaults.set(disabled.sorted(), forKey: key)
            busy.remove(item.id)
        }
        problem = nil
        do {
            switch action {
            case .install, .enable:
                if action == .install {
                    try await files.install(item)
                    installed.insert(item.id)
                    outdated.remove(item.id)
                }
                disabled.insert(item.id)
                try await enable(item)
            case .pause, .remove:
                await pause(item)
                if action == .remove {
                    if item.kind == .rules { try await blocking.clear() }
                    try await files.remove(item)
                    installed.remove(item.id)
                    outdated.remove(item.id)
                    disabled.remove(item.id)
                }
            }
        } catch { problem = error.localizedDescription }
    }

    private func enable(_ item: StoreListing) async throws {
        let data = try await files.verified(item)
        if let slot = item.slot {
            for other in items where other.slot == slot && other.id != item.id && active(other) { await pause(other) }
        }
        if item.kind == .rules {
            blocking.start { [weak self] in self?.windows().map(\.profile) ?? [] }
        } else {
            try effects.add(item, data: data, pages: pages)
        }
        disabled.remove(item.id)
    }

    private func pause(_ item: StoreListing) async {
        disabled.insert(item.id)
        for window in windows() { window.dismiss(item) }
        if item.kind == .rules { blocking.stop() }
        await effects.remove(item, pages: pages)
    }

    func open(_ item: StoreListing, in window: StockWindow, question: String = "") async {
        guard active(item), !window.profile.isPrivate else { return }
        let tab = window.current
        do {
            let data = try await files.verified(item)
            guard active(item), tab === window.current else { return }
            window.section = nil
            if item.kind == .native {
                let folder = Brand.applicationSupportURL.appending(path: "Saved Tools").appending(path: item.id)
                let panel = try NativeTool.panel(item, data: data, page: tab.webView, directory: folder, question: question)
                window.panel = (item, panel)
            } else if let page = tab.webView, let scheme = page.url?.scheme, ["http", "https"].contains(scheme) {
                try await effects.run(item, data: data, page: page)
            } else { window.error = "Open a website to use this mod." }
        } catch { window.error = error.localizedDescription }
    }
}
