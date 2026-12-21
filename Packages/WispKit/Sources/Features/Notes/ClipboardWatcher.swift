import AppKit
import BrowserCore
import Observation

/// Clipboard history: text copied while Wisp is the active app, newest first, kept in memory only (it's
/// gone when Wisp quits). Off by default. While on, it checks the pasteboard's change count twice a second,
/// and only while Wisp is in front, so copies in other apps are never read. Items that password managers
/// and other apps mark as concealed or transient are skipped, and so is text that looks like a password
/// or a one-time code.
@MainActor
@Observable
public final class ClipboardWatcher {
    public private(set) var history = ClipboardHistory()

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastChangeCount = NSPasteboard.general.changeCount
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// Whether a copy right now may be kept (false while a private window is in front). Set by Shell.
    @ObservationIgnored public var mayRecord: () -> Bool = { true }
    /// Set by `copy(text:)` so putting an item back on the clipboard doesn't add it again.
    @ObservationIgnored private var ownChangeCount: Int?

    public init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.becameActive() }
        })
        observers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.check(); self?.stopTimer() }
        })
        if NSApp.isActive { startTimer() }
    }

    /// Stops watching and forgets everything (the setting was turned off).
    public func stop() {
        stopTimer()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        history.clear()
    }

    public func clear() { history.clear() }
    public func remove(_ id: UUID) { history.remove(id: id) }

    /// Puts text from the history back on the clipboard (it moves to the top).
    public func copy(text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(text, forType: .string)
        ownChangeCount = board.changeCount
        lastChangeCount = board.changeCount
        history.add(text, at: Date())
    }

    private func becameActive() {
        // Whatever was copied in another app meanwhile isn't Wisp's to keep.
        lastChangeCount = NSPasteboard.general.changeCount
        startTimer()
    }

    private func startTimer() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func check() {
        let board = NSPasteboard.general
        let count = board.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        guard count != ownChangeCount, mayRecord() else { return }
        let types = (board.types ?? []).map(\.rawValue)
        guard ClipboardPolicy.shouldKeep(types: types), let text = board.string(forType: .string),
              !ClipboardPolicy.looksSecret(text) else { return }
        history.add(text, at: Date())
    }
}
