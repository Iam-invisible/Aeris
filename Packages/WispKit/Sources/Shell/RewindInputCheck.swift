import AppKit

/// Any new interaction while WebKit is answering could invalidate an earlier page's answer.
/// Observe events in this process only, and only for the duration of the preflight.
@MainActor
final class RewindInputCheck {
    private var monitor: Any?
    private(set) var changed = false

    init() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.changed = true }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
