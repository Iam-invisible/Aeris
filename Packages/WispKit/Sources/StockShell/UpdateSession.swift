import AppKit
import BrowserCore
import WebEngine

/// Transferred once to the new process. Private pages never enter the regular session store.
struct UpdateSession: Codable, Sendable {
    struct Tab: Codable {
        let url: URL?
        let title: String
        let pinned: Bool
        let state: Data?
    }

    struct Window: Codable {
        let title: String
        let frame: CGRect
        let space: UUID?
        let isPrivate: Bool
        let minimized: Bool
        let tabs: [Tab]
        let selected: Int
    }

    let windows: [Window]
    let front: Int
    let parent: pid_t

    @MainActor init(app: StockApplication, frontWindow: StockWindow) throws {
        parent = getpid()
        front = app.windows.firstIndex { $0 === frontWindow } ?? 0
        windows = try app.windows.map { window in
            let tabs = try window.tabs.map { controller in
                let tab = controller.tab
                guard Self.canRestore(tab.url) else { throw UpdateFailure.unsupportedPage }
                return Tab(url: tab.url, title: tab.title, pinned: tab.isPinned, state: controller.interactionStateData)
            }
            return Window(title: window.host.title, frame: window.host.frame, space: window.spaceID,
                          isPrivate: window.profile.isPrivate, minimized: window.host.isMiniaturized, tabs: tabs,
                          selected: window.tabs.firstIndex { $0 === window.current } ?? 0)
        }
        guard valid else { throw UpdateFailure.handoff }
    }

    private static func canRestore(_ url: URL?) -> Bool {
        guard let url else { return true }
        return ["http", "https", "file"].contains(url.scheme?.lowercased()) || url.absoluteString == "about:blank"
    }

    var valid: Bool {
        windows.indices.contains(front) && windows.allSatisfy { window in
            window.tabs.indices.contains(window.selected) && !(window.isPrivate && window.space != nil)
                && window.tabs.allSatisfy { Self.canRestore($0.url) }
        }
    }

    @MainActor func restore(in app: StockApplication) -> StockWindow {
        let reopened = windows.map { saved in
            let profile: WebProfile = saved.isPrivate ? .makePrivate(disposable: true)
                : saved.space.map { .isolated(spaceID: $0) } ?? .standard
            return app.open(profile: profile, title: saved.title, spaceID: saved.space, restoring: saved)
        }
        let active = reopened[front]
        active.host.makeKeyAndOrderFront(nil)
        return active
    }
}
