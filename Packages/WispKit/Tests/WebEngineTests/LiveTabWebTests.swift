import Foundation
import Testing
import WebKit
import WebEngine

@MainActor @Suite("Live Tab selection", .serialized)
struct LiveTabWebTests {
    @Test func picksThenReadsOnlyTheOriginalPage() async throws {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 500))
        let url = URL(string: "https://example.org/")!
        web.loadHTMLString("<p id='score'>10</p><textarea>draft</textarea>", baseURL: url)
        for _ in 0..<100 {
            if await PageWatchScript.read("#score", in: web) == "10" { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(await PageWatchScript.read("textarea", in: web) == nil)
        let selection = Task { await PageWatchScript.pick(in: web) }
        try await Task.sleep(for: .milliseconds(120))
        _ = try await web.evaluateJavaScript("""
        const score = document.querySelector('#score');
        for (const kind of ['mousemove', 'click']) score.dispatchEvent(new MouseEvent(kind, {bubbles:true}));
        score.innerText = '11';
        """)
        await PageWatchScript.stop(in: web)
        let result = try #require(await selection.value)
        #expect(result.text == "10")
        #expect(await PageWatchScript.read(result.selector, in: web, matching: url) == "11")
        #expect(await PageWatchScript.read(result.selector, in: web, matching: url.appendingPathComponent("other")) == nil)
    }
}
