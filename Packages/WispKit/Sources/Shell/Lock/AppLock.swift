import AppKit
import BrowserCore
import Passwords

/// The Touch ID lock for Spaces and private windows: which are open now, asking to open one, and closing them
/// again when the Mac locks or sleeps or Wisp has been in the background long enough (Settings ▸ Privacy).
///
/// The rules are `AppLockState` in BrowserCore; this feeds it AppKit's events. Costs nothing until a Space is locked
/// or private windows are: `start` only listens when something can be locked, and checks again when settings change.
@MainActor @Observable
final class AppLock {
    static let shared = AppLock()

    private(set) var state = AppLockState()
    /// A Touch ID question is up, so a second one isn't asked on top.
    private(set) var isAsking = false

    @ObservationIgnored private var settings: SettingsStore?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var relockTimer: Task<Void, Never>?

    private var delay: RelockDelay { settings?.settings.lock.relock ?? .fiveMinutes }

    /// Whether anything can be locked at all.
    private var hasLocks: Bool {
        guard let settings = settings?.settings else { return false }
        return settings.lock.lockPrivateWindows || settings.spaces.contains(where: \.isLocked)
    }

    func start(settings: SettingsStore) {
        self.settings = settings
        observeSettings()
    }

    /// Starts or stops listening as Spaces get locked or private windows' lock is switched.
    private func observeSettings() {
        withObservationTracking { updateObservers() } onChange: {
            Task { @MainActor in AppLock.shared.observeSettings() }
        }
    }

    /// Listens while something can be locked, and stops when nothing can. Called after settings change.
    func updateObservers() {
        if hasLocks, observers.isEmpty {
            let app = NotificationCenter.default
            let workspace = NSWorkspace.shared.notificationCenter
            let distributed = DistributedNotificationCenter.default()
            observers = [
                (app, app.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.leftWisp() }
                }),
                (app, app.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.cameBack() }
                }),
                (workspace, workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.lockAll() }
                }),
                (workspace, workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.lockAll() }
                }),
                (workspace, workspace.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.lockAll() }
                }),
                // The lock screen (⌃⌘Q, the screen saver's password, closing the lid).
                (distributed, distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { AppLock.shared.lockAll() }
                }),
            ]
        } else if !hasLocks, !observers.isEmpty {
            for (center, observer) in observers { center.removeObserver(observer) }
            observers = []
            relockTimer?.cancel()
        }
    }

    func isLocked(_ key: LockKey) -> Bool { state.isLocked(key) }

    /// Opens a lock without asking: for one you just turned on, or private windows when none were open.
    func open(_ key: LockKey) { state.unlock(key) }

    /// Asks for Touch ID (or the Mac's password) and opens `key` if it's you. `name` finishes "Wisp is trying to unlock …".
    @discardableResult
    func unlock(_ key: LockKey, name: String) async -> Bool {
        guard state.isLocked(key) else { return true }
        guard !isAsking else { return false }
        isAsking = true
        defer { isAsking = false }
        guard await OwnerCheck.confirm("unlock \(name)") else { return false }
        state.unlock(key)
        return true
    }

    /// Asks before something that takes a lock away (turning a Space's lock off).
    func confirmRemoving(_ name: String) async -> Bool {
        await confirmOwner("stop locking \(name)")
    }

    /// Asks for Touch ID or the Mac's password before something a lock protects (deleting a locked Space).
    /// `reason` finishes "Wisp wants to …".
    func confirmOwner(_ reason: String) async -> Bool {
        guard !isAsking else { return false }
        isAsking = true
        defer { isAsking = false }
        return await OwnerCheck.confirm(reason)
    }

    /// Window ▸ Lock Now, or the Mac locking.
    func lockAll() {
        relockTimer?.cancel()
        state.lockAll()
    }

    private func leftWisp() {
        _ = state.leftWisp(at: .now, delay: delay)
        relockTimer?.cancel()
        // Locks while Wisp is still in the background, so Mission Control and window thumbnails show the cover too.
        guard let seconds = delay.seconds, seconds > 0 else { return }
        relockTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.state.lockAll()
        }
    }

    private func cameBack() {
        relockTimer?.cancel()
        _ = state.cameBack(at: .now, delay: delay)
    }
}
