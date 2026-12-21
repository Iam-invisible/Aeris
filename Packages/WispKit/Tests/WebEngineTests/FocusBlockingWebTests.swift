import Foundation
import Testing
import WebKit
@testable import BrowserCore
@testable import WebEngine

/// Focus mode's blocking in a real tab: a blocked site shows the reminder page instead of loading, and
/// "Open anyway" asks for it to be allowed.
@MainActor
@Suite("Focus blocking", .serialized)
struct FocusBlockingWebTests {
    @Test func blockedSiteShowsTheReminder() async throws {
        var allowed: [URL] = []
        FocusBlocking.check = { url in
            url.host() == "distracting.example"
                ? FocusBlock(icon: "🌙", title: "You're focusing",
                             message: "distracting.example is on your list of distracting sites. Your focus session ends soon.",
                             allowTitle: "Open anyway")
                : nil
        }
        FocusBlocking.allow = { allowed.append($0) }
        defer {
            FocusBlocking.check = nil
            FocusBlocking.allow = nil
        }
        let profile = WebProfile(id: "focus-test", isPrivate: true, dataStore: .nonPersistent())
        profile.httpsOnly = false
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        controller.load(URL(string: "https://distracting.example/watch")!)
        var text = ""
        for _ in 0..<200 where !text.contains("focusing") {
            try await Task.sleep(for: .milliseconds(20))
            text = (try? await webView.evaluateJavaScript("document.body ? document.body.innerText : ''") as? String) ?? ""
        }
        #expect(text.contains("You're focusing"))
        #expect(text.contains("distracting.example"))
        #expect(webView.url?.host() == "distracting.example")
        _ = try await webView.evaluateJavaScript("[...document.querySelectorAll('a')].find(a => a.textContent === 'Open anyway').click()")
        for _ in 0..<100 where allowed.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(allowed.map(\.host) == ["distracting.example"])
        controller.tearDown()
    }
}
