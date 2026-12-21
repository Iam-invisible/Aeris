import CoreGraphics
import Foundation
import Observation

/// One tab's user-visible state. It's deliberately WebKit-free: the live `WKWebView` lives in
/// `WebEngine.TabWebController`, which is only created when the tab is first shown.
/// (Named `BrowserTab` because SwiftUI has its own `Tab`.)
@MainActor
@Observable
public final class BrowserTab: Identifiable {
    public let id: UUID
    public var url: URL?
    public var title: String
    public var mark: TabMark?
    public var openedAt = Date.now
    public var readingMinutes: Int?
    /// A name shown instead of the page's title: typed by the user, or made by the assistant.
    public var customTitle: String?
    /// True when `customTitle` came from the assistant automatically. Those follow the page (they're checked
    /// again when each page loads); a name the user typed or asked for stays until they reset it.
    public var customTitleIsAutomatic = false
    public var isPinned: Bool
    /// The folder this tab is in (`TabStore.folders`), if any. Set by `TabStore`, which keeps it in step.
    public var folderID: UUID?
    public var favicon: CGImage?
    public var isLoading = false
    public var estimatedProgress: Double = 0
    public var canGoBack = false
    public var canGoForward = false
    /// When the tab was last in front (set when it's selected and when it's left). Tab sleep measures idle time from here.
    public var lastActivated: Date
    /// True while the tab has no web view because it was put to sleep to save memory.
    public var isSleeping = false
    /// The page as it looked when the tab went to sleep (JPEG), shown instantly while it wakes up. While the tab
    /// sleeps it's only held here in private windows; other tabs keep it in `SleepSnapshotStore` (on disk) and
    /// read it back when they wake.
    @ObservationIgnored public var sleepSnapshot: Data?
    /// The tab's sleep snapshot is in `SleepSnapshotStore.shared`.
    @ObservationIgnored public var sleepSnapshotIsStored = false

    /// The sleep snapshot, wherever it's kept. Reads the disk for a stored one, so call it when it's needed
    /// (waking, the tab overview), not on every redraw.
    public func loadSleepSnapshot() -> Data? {
        sleepSnapshot ?? (sleepSnapshotIsStored ? SleepSnapshotStore.shared.read(for: id) : nil)
    }
    /// True from wake-up until the restored page has painted, so the snapshot covers the blank page.
    public var isWaking = false
    /// Requests Shields blocked on the current page (resets when a new page starts).
    public var blockedCount = 0
    /// Which sites those blocked requests went to, for "Who's tracking this page" (resets with `blockedCount`).
    public var trackers = PageTrackers()
    /// What the current page has asked to use (camera, microphone, location), so the Shields panel can show it.
    public var askedPermissions: Set<SitePermission> = []
    /// The current page looks like an article Reader can show (resets when a new page starts).
    public var isReaderAvailable = false
    /// The current page's language (a BCP-47 code like "fr"), when it could be told. Resets per page.
    public var pageLanguage: String?
    /// Something on the page is playing sound right now.
    public var isAudible = false
    /// The user muted this tab. Kept across pages in the same tab.
    public var isMuted = false
    /// This tab's own volume, 0…1 (1 is the page's own level). Kept across pages in the same tab, like mute.
    public var volume: Double = 1

    /// Archived `WKWebView.interactionState` (back/forward list + scroll) waiting to be restored.
    @ObservationIgnored public var pendingInteractionState: Data?

    public init(id: UUID = UUID(), url: URL? = nil, title: String = "", isPinned: Bool = false,
                interactionState: Data? = nil) {
        self.id = id
        self.url = url
        self.title = title
        self.isPinned = isPinned
        self.pendingInteractionState = interactionState
        self.lastActivated = .now
    }

    public var displayTitle: String {
        if let customTitle, !customTitle.isEmpty { return customTitle }
        if !title.isEmpty { return title }
        if let host = url?.host() { return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host }
        return "New Tab"
    }

    /// The page's own title when a custom name is showing (for tooltips), else nil.
    public var originalTitleIfRenamed: String? {
        guard let customTitle, !customTitle.isEmpty else { return nil }
        return title.isEmpty ? (displayHost ?? "New Tab") : title
    }

    /// Gives the tab a name. `automatic` names never replace one the user typed.
    public func rename(to name: String?, automatic: Bool) {
        if automatic, customTitle != nil, !customTitleIsAutomatic { return }
        customTitle = name
        customTitleIsAutomatic = automatic && name != nil
    }

    /// Host without "www.", used for the address pill.
    public var displayHost: String? {
        guard let host = url?.host() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
