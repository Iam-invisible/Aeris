import BrowserCore
import Testing
import WebKit
@testable import WebEngine

@MainActor
final class PeekDelegate: TabWebControllerDelegate {
    var wantsPeek = true
    var peeked: [(URL, Bool)] = []
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {}
    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView? { nil }
    func tabControllerDidRequestClose(_ controller: TabWebController) {}
    func tabControllerStateDidChange(_ controller: TabWebController) {}
    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {}
    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {}
    func tabController(_ controller: TabWebController, peekAt url: URL, shiftClicked: Bool) -> Bool {
        peeked.append((url, shiftClicked))
        return wantsPeek
    }
}

/// A clicked link is offered to Peek first; when Peek takes it, the page itself doesn't navigate.
@MainActor
@Suite("Peek")
struct PeekWebTests {
    let page = URL(string: "data:text/html,<title>Home</title><a href='https://peek.test/story?utm_source=x'>story</a>")!

    func load(_ delegate: PeekDelegate) async throws -> TabWebController {
        let profile = WebProfile(id: "peek-test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController(tab: BrowserTab(url: page), profile: profile)
        controller.delegate = delegate
        let webView = controller.ensureWebView()
        for _ in 0..<250 where webView.isLoading || controller.tab.title != "Home" {
            try await Task.sleep(for: .milliseconds(20))
        }
        return controller
    }

    @Test func peekTakesTheLinkAndThePageStays() async throws {
        let delegate = PeekDelegate()
        let controller = try await load(delegate)
        _ = try await controller.webView?.evaluateJavaScript("document.querySelector('a').click()")
        for _ in 0..<100 where delegate.peeked.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(100))
        #expect(delegate.peeked.count == 1)
        // Peek gets the cleaned link (tracking parameters removed) and knows it wasn't a Shift-click.
        #expect(delegate.peeked.first?.0.absoluteString == "https://peek.test/story")
        #expect(delegate.peeked.first?.1 == false)
        #expect(controller.webView?.url?.scheme == "data")
        controller.tearDown()
    }
}
