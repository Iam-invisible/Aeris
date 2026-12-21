import AppKit
import BrowserCore
import DesignSystem

/// Holds only windows opened by this first-run handoff. Their title bars and
/// shadows must fade with the content, including outside the intro's soft edges.
@MainActor
final class CloudReveal {
    private static let browserReady = 0.72
    private var windows: [(window: NSWindow, behavior: NSWindow.AnimationBehavior)] = []

    /// Called before showWindow so the first frame is already transparent.
    func prepare(_ window: NSWindow) {
        windows.append((window, window.animationBehavior))
        window.animationBehavior = .none
        window.alphaValue = 0
    }

    func advance(to progress: Double) {
        let t = min(1, max(0, progress / Self.browserReady))
        let opacity = t * t * (3 - 2 * t)
        for entry in windows { entry.window.alphaValue = opacity }
    }

    func finish() {
        for entry in windows {
            entry.window.alphaValue = 1
            entry.window.animationBehavior = entry.behavior
        }
        windows.removeAll()
    }

    /// Start the clock after session restoration. Expensive first layout must
    /// never consume the animation and expose an already opaque window.
    func clear(over overlay: NSWindow, sky: FlightBackdrop, motion: MotionPreset) async {
        defer { finish() }
        let duration: Duration = switch motion {
        case .calm: .seconds(2.55)
        case .standard: .seconds(2.1)
        case .snappy: .seconds(1.55)
        case .off: .zero
        }
        guard duration > .zero, motion.allowsAmbientMotion else { return }
        for entry in windows { entry.window.contentView?.layoutSubtreeIfNeeded() }
        await Task.yield()
        let start = ContinuousClock.now
        while !Task.isCancelled && motion.allowsAmbientMotion {
            let p = min(1, start.duration(to: .now) / duration)
            advance(to: p)
            sky.clearing = Float(p)
            if p >= Self.browserReady && !overlay.ignoresMouseEvents {
                overlay.ignoresMouseEvents = true
            }
            // Taper the last wisps at the window level as well. This also
            // clears a stale drawable if Metal stops presenting during setup.
            let tail = max(0, (p - 0.62) / 0.38)
            overlay.alphaValue = 1 - tail * tail * (3 - 2 * tail)
            if p == 1 { break }
            do { try await Task.sleep(for: .milliseconds(16)) } catch { break }
        }
    }
}
