import BrowserCore
import Testing
import WebKit
@testable import WebEngine

/// Exercise the tab delegate with real WebKit requests and an unregistered test scheme.
/// Nothing here depends on the system browser or opens a real application.
@MainActor
@Suite("App handoffs during page loads", .serialized)
struct ExternalAppLinkWebTests {
    private final class Probe: NSObject, WKNavigationDelegate {
        let tab = TabWebController(tab: BrowserTab(), profile: .makePrivate())
        var decisions: [String: WKNavigationActionPolicy] = [:]

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
            let result = await tab.webView(webView, decidePolicyFor: action, preferences: preferences)
            if let url = action.request.url { decisions[url.absoluteString] = result.0 }
            return result
        }
    }

    @Test func directLoadFrameAndRedirectCannotLeaveWisp() async throws {
        let probe = Probe()
        let web = probe.tab.ensureWebView()
        web.navigationDelegate = probe
        defer { probe.tab.tearDown() }
        let direct = "wisp-unregistered-test://restore"
        let frame = "wisp-unregistered-test://frame"
        let redirect = "wisp-unregistered-test://redirect"
        web.load(URLRequest(url: URL(string: direct)!))
        for _ in 0..<150 where probe.decisions[direct] == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(probe.decisions[direct] == .cancel)

        let page = URL(string: "https://startup.test/")!
        web.loadSimulatedRequest(URLRequest(url: page), responseHTML: "<iframe src='\(frame)'></iframe>")
        for _ in 0..<150 where probe.decisions[frame] == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(probe.decisions[page.absoluteString] == .allow)
        #expect(probe.decisions[frame] == .cancel)
        _ = try await web.evaluateJavaScript("location.href = '\(redirect)'; 1")
        for _ in 0..<150 where probe.decisions[redirect] == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(probe.decisions[redirect] == .cancel)
        #expect(web.url == page)
    }
}
