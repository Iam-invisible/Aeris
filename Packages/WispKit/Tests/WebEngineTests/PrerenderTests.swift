import BrowserCore
import Testing
import WebKit
@testable import WebEngine

@MainActor
final class RecordingDelegate: TabWebControllerDelegate {
    var visits: [(URL, Bool)] = []
    func tabController(_ controller: TabWebController, openInNewTab url: URL, inBackground: Bool) {}
    func tabController(_ controller: TabWebController, createPopupWith configuration: WKWebViewConfiguration,
                       inBackground: Bool) -> WKWebView? { nil }
    func tabControllerDidRequestClose(_ controller: TabWebController) {}
    func tabControllerStateDidChange(_ controller: TabWebController) {}
    func tabController(_ controller: TabWebController, didVisit url: URL, title: String, typed: Bool) {
        visits.append((url, typed))
    }
    func tabController(_ controller: TabWebController, didUpdateTitle title: String, for url: URL) {}
}

/// The hidden pre-rendered page must stay out of history until the user actually opens it.
@MainActor
@Suite("Pre-render")
struct PrerenderTests {
    let url = URL(string: "data:text/html,<title>Ready</title><p>hi</p>")!

    func waitForLoad(_ controller: TabWebController) async throws {
        for _ in 0..<250 {
            if let webView = controller.webView, !webView.isLoading, webView.url != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(50))
    }

    @Test func loadsHiddenAndRecordsTheVisitOnlyWhenAdopted() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController.prerender(url, profile: profile, size: CGSize(width: 800, height: 600))
        #expect(controller.isPrerender)
        try await waitForLoad(controller)
        #expect(controller.tab.title == "Ready")

        let delegate = RecordingDelegate()
        controller.adoptPrerender(delegate: delegate, typed: true)
        #expect(!controller.isPrerender)
        #expect(delegate.visits.count == 1)
        #expect(delegate.visits.first?.1 == true)
    }

    @Test func discardedPrerenderNeverReachesHistory() async throws {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        let controller = TabWebController.prerender(url, profile: profile, size: CGSize(width: 800, height: 600))
        let delegate = RecordingDelegate()
        try await waitForLoad(controller)
        controller.tearDown()
        #expect(delegate.visits.isEmpty)
        #expect(controller.webView == nil)
    }
}
