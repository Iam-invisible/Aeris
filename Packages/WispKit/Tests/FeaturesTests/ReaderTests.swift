import BrowserCore
import Testing
import WebKit
@testable import Reader

/// Readability on real pages in a real (off-screen) WKWebView, and the reader HTML.
@MainActor
@Suite("Reader")
struct ReaderTests {
    private func load(_ html: String) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://news.example/story")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        return webView
    }

    private var articleHTML: String {
        let paragraph = "The river rose through the night, and by morning the old bridge was gone. Residents gathered on the bank to watch the water, which carried branches, fences and the occasional boat downstream. "
        let body = (1...8).map { "<p>\(paragraph) Paragraph \($0).</p>" }.joined()
        return """
        <html lang="en"><head><title>Flood takes the old bridge – News</title></head><body>
        <nav><a href="/">Home</a> <a href="/world">World</a></nav>
        <div class="ad">Buy now!</div>
        <article><h1>Flood takes the old bridge</h1><p class="byline">By A. Reporter</p>\(body)
        <script>window.tracked = true</script></article>
        <footer>© News</footer></body></html>
        """
    }

    @Test func findsAndExtractsAnArticle() async throws {
        let webView = try await load(articleHTML)
        #expect(await ReaderExtractor.isReaderable(webView))
        let article = try await ReaderExtractor.extract(from: webView)
        #expect(article.title.contains("Flood takes the old bridge"))
        #expect(article.content.contains("Paragraph 8"))
        #expect(!article.content.contains("Buy now"))
        #expect(!article.content.contains("<script"))
        #expect(article.length > 1_000)
        // The page itself is untouched (Readability works on a copy).
        let navStillThere = try await webView.evaluateJavaScript("document.querySelector('nav') !== null") as? Bool
        #expect(navStillThere == true)
    }

    @Test func leavesOutWikipediaStyleClutter() async throws {
        let html = articleHTML.replacingOccurrences(of: "<p class=\"byline\">", with: """
            <table class="infobox"><tr><td>Temporal range</td></tr></table>
            <h2>History<span class="mw-editsection">[edit]</span></h2><p class="byline">
            """)
        let webView = try await load(html)
        let article = try await ReaderExtractor.extract(from: webView)
        #expect(article.content.contains("History"))
        #expect(!article.content.contains("[edit]"))
        #expect(!article.content.contains("Temporal range"))
        let pageUntouched = try await webView.evaluateJavaScript("document.querySelector('.infobox') !== null") as? Bool
        #expect(pageUntouched == true)
    }

    @Test func aShortPageIsNotAnArticle() async throws {
        let webView = try await load("<html><body><button>Sign in</button><p>Hello</p></body></html>")
        #expect(await ReaderExtractor.isReaderable(webView) == false)
        await #expect(throws: ReaderExtractor.Failure.self) { try await ReaderExtractor.extract(from: webView) }
    }

    @Test func readerHTMLEscapesTheTitleAndBlocksScripts() {
        let article = ReaderArticle(title: "<b>Tom & Jerry</b>", byline: "\"Ann\"", content: "<p>Hi</p>", length: 4_200)
        var style = ReaderStyle()
        style.theme = .sepia
        style.font = .sansSerif
        let html = ReaderPage.html(for: article, style: style)
        #expect(html.contains("&lt;b&gt;Tom &amp; Jerry&lt;/b&gt;"))
        #expect(html.contains("&quot;Ann&quot;"))
        #expect(html.contains("default-src 'none'"))
        #expect(html.contains("data-theme=\"sepia\""))
        #expect(html.contains("data-font=\"sansSerif\""))
        #expect(html.contains("3 min read"))
    }

    /// The summary card is filled in from outside, even with the reader's scripts off: laid out in blocks like the
    /// assistant panel, with the model's text escaped so none of it is read as HTML.
    @Test func summaryCardLaysOutEscapedText() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let article = ReaderArticle(title: "Bridge", content: "<p>Text</p>", length: 2_000)
        webView.loadHTMLString(ReaderPage.html(for: article, style: ReaderStyle()), baseURL: URL(string: "https://news.example/story")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        let hidden = "document.getElementById('reader-summary').hidden"
        #expect(try await webView.evaluateJavaScript(hidden) as? Bool == true)

        let text = "• It's \"done\" <b>now</b>\n• Second"
        _ = try await webView.evaluateJavaScript(ReaderPage.summaryScript(for: .text(text)))
        #expect(try await webView.evaluateJavaScript(hidden) as? Bool == false)
        let items = "Array.from(document.querySelectorAll('#reader-summary li')).map(li => li.textContent)"
        #expect(try await webView.evaluateJavaScript(items) as? [String] == ["It's \"done\" <b>now</b>", "Second"])
        #expect(try await webView.evaluateJavaScript("document.querySelector('#reader-summary b') === null") as? Bool == true)

        let styled = "## Pros\n**Fast** and `small`\n1. One"
        _ = try await webView.evaluateJavaScript(ReaderPage.summaryScript(for: .text(styled), animated: true))
        let shape = "['h4','strong','code','ol li','.breeze'].map(s => document.querySelectorAll('#reader-summary ' + s).length)"
        let counts = try await webView.evaluateJavaScript(shape) as? [Int]
        #expect(counts?.prefix(4) == [1, 1, 1, 1])
        // Reduce Motion may be on where the tests run; otherwise every word breezes in.
        #expect(counts?.last == 0 || counts?.last == 5)
        let words = "document.querySelector('#reader-summary .body').textContent.replace(/\\s+/g, ' ').trim()"
        #expect(try await webView.evaluateJavaScript(words) as? String == "ProsFast and smallOne")

        _ = try await webView.evaluateJavaScript(ReaderPage.summaryScript(for: nil))
        #expect(try await webView.evaluateJavaScript(hidden) as? Bool == true)
    }
}
