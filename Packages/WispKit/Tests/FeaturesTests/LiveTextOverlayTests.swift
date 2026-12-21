import AppKit
import Testing
import WebKit
@testable import LiveText

/// Select Text in Image on a real page: the picture under the menu's spot is found, read, and its text offered.
@MainActor
@Suite("Live Text overlay")
struct LiveTextOverlayTests {
    @Test func readsTheTextInAPictureUnderThePoint() async throws {
        guard LiveTextOverlay.isSupported else { return }
        let svg = """
        <svg xmlns='http://www.w3.org/2000/svg' width='480' height='160'><rect width='480' height='160' fill='#fff8d6'/>\
        <text x='24' y='70' font-family='Helvetica' font-size='40' fill='#222'>Lab closes at 5 PM</text></svg>
        """
        let source = "data:image/svg+xml;base64," + Data(svg.utf8).base64EncodedString()
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 900, height: 700), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: WKWebViewConfiguration())
        window.contentView = webView
        window.orderFrontRegardless()
        webView.loadHTMLString("""
            <html><body style="margin:0"><p style="height:100px;margin:0">Above</p>
            <img src="\(source)" width="480" height="160" style="display:block;margin-left:40px"></body></html>
            """, baseURL: URL(string: "https://school.example/")!)
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(300))

        // The middle of the picture, as a right-click there would report it (this view's own coordinates).
        let css = CGPoint(x: 40 + 240, y: 100 + 80)
        let point = webView.isFlipped ? css : CGPoint(x: css.x, y: webView.bounds.height - css.y)
        let outcome = await LiveTextOverlay.shared.show(at: point, in: webView)
        // .textOnly on Macs whose Live Text model can't run (Vision's quick reader found the words instead).
        #expect(outcome == .shown || outcome == .textOnly)
        #expect(LiveTextOverlay.shared.currentText?.contains("Lab closes") == true)
        #expect(LiveTextOverlay.shared.isSelectable == (outcome == .shown))
        LiveTextOverlay.shared.dismiss()
        #expect(LiveTextOverlay.shared.currentText == nil)
    }
}
