import AppKit
import Testing
@testable import Shell

@MainActor
struct CloudRevealTests {
    @Test func onlyNewWindowsFadeAndRecoverTheirAnimationBehavior() {
        _ = NSApplication.shared
        let windows = (0..<3).map { _ in
            NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 500),
                     styleMask: .titled, backing: .buffered, defer: true)
        }
        let cloud = CloudReveal()
        let staged = windows.prefix(2)
        for window in staged {
            window.animationBehavior = .documentWindow
            cloud.prepare(window)
            #expect(window.alphaValue == 0)
            #expect(window.animationBehavior == .none)
        }
        var previous = CGFloat.zero
        for step in 0...100 {
            cloud.advance(to: Double(step) / 100)
            let alpha = windows[0].alphaValue
            #expect(alpha >= previous && alpha <= 1)
            #expect(alpha - previous < 0.03)
            #expect(windows[1].alphaValue == alpha)
            #expect(windows[2].alphaValue == 1)
            if step >= 72 { #expect(alpha == 1) }
            previous = alpha
        }
        cloud.finish()
        for window in staged { #expect(window.animationBehavior == .documentWindow) }
    }

    @Test func interruptedRevealCannotLeaveAnInvisibleWindow() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
        let original = window.animationBehavior
        let cloud = CloudReveal()
        cloud.prepare(window)
        cloud.advance(to: 0.25)
        #expect(window.alphaValue > 0 && window.alphaValue < 1)
        cloud.finish()
        cloud.finish()
        cloud.advance(to: 0)
        #expect(window.alphaValue == 1)
        #expect(window.animationBehavior == original)
    }
}
