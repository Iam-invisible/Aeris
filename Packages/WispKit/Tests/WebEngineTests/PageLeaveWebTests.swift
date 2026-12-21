import AppKit
import Testing
import WebKit
@testable import WebEngine

/// Floating windows over a page (the saved-password menu) learn when the page stops taking typing or the window
/// is covered by the Touch ID lock, so they don't linger above another tab or the lock cover.
@MainActor
@Suite("Page leave signals", .serialized)
struct PageLeaveWebTests {
    @MainActor final class Log {
        var lostFocus: [ObjectIdentifier] = []
        var covered: [ObjectIdentifier] = []
    }

    @Test func focusLeavingAndCoveringAreReported() {
        let log = Log()
        WispWebView.addPageLeaveHandler { leave in
            switch leave {
            case .lostFocus(let webView): log.lostFocus.append(ObjectIdentifier(webView))
            case .windowCovered(let window): log.covered.append(ObjectIdentifier(window))
            }
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WispWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300), configuration: WKWebViewConfiguration())
        window.contentView?.addSubview(webView)
        let id = ObjectIdentifier(webView)

        // Typing focus moves away (another tab, a Wisp page or a cover takes it).
        #expect(window.makeFirstResponder(webView))
        log.lostFocus.removeAll()
        _ = window.makeFirstResponder(nil)
        #expect(log.lostFocus.contains(id))

        // The whole window is covered.
        WispWebView.windowCovered(window)
        #expect(log.covered == [ObjectIdentifier(window)])

        // The page leaves its window.
        log.lostFocus.removeAll()
        webView.removeFromSuperview()
        #expect(log.lostFocus.contains(id))
        window.close()
    }
}
