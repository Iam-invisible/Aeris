import Foundation
import Testing
import WebKit
@testable import PageTranslation

/// Page translation without the Translation framework: real off-screen web views, a fake translator.
@MainActor
@Suite("Page translation")
struct PageTranslationTests {
    static let page = """
    <html lang="en"><head><title>Test page</title></head><body>
    <p id="p1">  Hello world  </p>
    <p id="p2">Read the <b>bold</b> part.</p>
    <p id="code">Run <code>make build</code> now.</p>
    <p id="skip">Keep <span class="notranslate">Wisp Browser</span> as is.</p>
    <div translate="no" id="no">Brand name</div>
    <div contenteditable="true" id="edit">Your draft</div>
    <input id="field" placeholder="Search the web">
    <img id="pic" alt="A cat" src="data:,">
    <script>var greeting = "hello there";</script>
    <p id="num">  123  </p>
    </body></html>
    """

    static let fake = PageTextTranslator.ordered { texts in texts.map { "[" + $0.uppercased() + "]" } }

    func load(_ html: String) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://page.test/")!)
        for _ in 0..<250 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(50))
        return webView
    }

    func js(_ script: String, in webView: WKWebView) async throws -> String {
        try await webView.evaluateJavaScript(script) as? String ?? ""
    }

    // MARK: Translating and restoring

    @Test func translatesTextAndSkipsWhatShouldStay() async throws {
        let webView = try await load(Self.page)
        let count = try await PageTextTranslator(webView: webView).run(translate: Self.fake)
        #expect(count > 0)

        // Whitespace around the text is kept.
        #expect(try await js("document.getElementById('p1').textContent", in: webView) == "  [HELLO WORLD]  ")
        #expect(try await js("document.getElementById('p2').innerHTML", in: webView) == "[READ THE] <b>[BOLD]</b> [PART.]")
        #expect(try await js("document.getElementById('code').innerHTML", in: webView) == "[RUN] <code>make build</code> [NOW.]")
        #expect(try await js("document.querySelector('.notranslate').textContent", in: webView) == "Wisp Browser")
        #expect(try await js("document.getElementById('skip').innerHTML", in: webView)
                == "[KEEP] <span class=\"notranslate\">Wisp Browser</span> [AS IS.]")
        #expect(try await js("document.getElementById('no').textContent", in: webView) == "Brand name")
        #expect(try await js("document.getElementById('edit').textContent", in: webView) == "Your draft")
        #expect(try await js("document.querySelector('script').textContent", in: webView) == "var greeting = \"hello there\";")
        #expect(try await js("document.getElementById('num').textContent", in: webView) == "  123  ")
        // Attributes and the title.
        #expect(try await js("document.getElementById('field').placeholder", in: webView) == "[SEARCH THE WEB]")
        #expect(try await js("document.getElementById('pic').alt", in: webView) == "[A CAT]")
        #expect(try await js("document.title", in: webView) == "[TEST PAGE]")
    }

    @Test func showOriginalRestoresThePageExactly() async throws {
        let webView = try await load(Self.page)
        let original = try await js("document.body.innerHTML", in: webView)
        let translator = PageTextTranslator(webView: webView)
        try await translator.run(translate: Self.fake)
        #expect(try await js("document.body.innerHTML", in: webView) != original)

        await translator.restore()
        #expect(try await js("document.body.innerHTML", in: webView) == original)
        #expect(try await js("document.title", in: webView) == "Test page")
    }

    @Test func modelShowOriginalRestoresAndGoesIdle() async throws {
        let webView = try await load(Self.page)
        let original = try await js("document.body.innerHTML", in: webView)
        try await PageTextTranslator(webView: webView).run(translate: Self.fake)

        let model = PageTranslationModel()
        model.showOriginal(webView)
        for _ in 0..<100 where try await js("document.body.innerHTML", in: webView) != original {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try await js("document.body.innerHTML", in: webView) == original)
        #expect(model.state(for: webView) == .idle)
    }

    @Test func translatingAgainStartsFromTheOriginals() async throws {
        let webView = try await load(Self.page)
        try await PageTextTranslator(webView: webView).run(translate: Self.fake)
        try await PageTextTranslator(webView: webView).run(translate: Self.fake)
        #expect(try await js("document.getElementById('p1').textContent", in: webView) == "  [HELLO WORLD]  ")
    }

    @Test func pageScriptsCannotSeeTheSavedOriginals() async throws {
        let webView = try await load(Self.page)
        try await PageTextTranslator(webView: webView).run(translate: Self.fake)
        #expect(try await js("typeof window.__wispTranslate", in: webView) == "undefined")
    }

    @Test func emptyPageHasNothingToTranslate() async throws {
        let webView = try await load("<html><body><p>  </p><code>let x = 1</code></body></html>")
        await #expect(throws: PageTranslationError.nothingToTranslate) {
            try await PageTextTranslator(webView: webView).run(translate: Self.fake)
        }
    }

    @Test func translatesInBatchesAndReportsProgress() async throws {
        let paragraphs = (1...7).map { "<p>Paragraph number \($0)</p>" }.joined()
        let webView = try await load("<html><body>\(paragraphs)</body></html>")
        var batchSizes: [Int] = []
        var progress: [Double] = []
        let translator = PageTextTranslator(webView: webView, maxBatchCount: 3)
        try await translator.run(translate: { segments in
            batchSizes.append(segments.count)
            return Dictionary(uniqueKeysWithValues: segments.map { ($0.id, "Translated " + $0.text) })
        }, progress: { progress.append($0) })
        #expect(batchSizes == [3, 3, 1])
        #expect(progress.first == 0)
        #expect(progress.last == 1)
        #expect(progress == progress.sorted())
        #expect(try await js("document.querySelector('p').textContent", in: webView) == "Translated Paragraph number 1")
    }

    @Test func cancellingStopsBeforeTheNextBatch() async throws {
        let paragraphs = (1...6).map { "<p>Paragraph number \($0)</p>" }.joined()
        let webView = try await load("<html><body>\(paragraphs)</body></html>")
        var calls = 0
        await #expect(throws: CancellationError.self) {
            try await PageTextTranslator(webView: webView, maxBatchCount: 2).run(
                translate: { segments in
                    calls += 1
                    return Dictionary(uniqueKeysWithValues: segments.map { ($0.id, "X") })
                },
                isCancelled: { calls >= 1 })
        }
        #expect(calls == 1)
    }

    // MARK: What gets sent

    @Test func repeatedTextIsTranslatedOnce() async throws {
        let menu = String(repeating: "<p>Main menu</p>", count: 5)
        let webView = try await load("<html><body>\(menu)<p>Something else</p></body></html>")
        var sent: [String] = []
        try await PageTextTranslator(webView: webView).run(translate: { segments in
            sent += segments.map(\.text)
            return Dictionary(uniqueKeysWithValues: segments.map { ($0.id, "T:" + $0.text) })
        })
        #expect(sent.sorted() == ["Main menu", "Something else"])
        #expect(try await js("[...document.querySelectorAll('p')].map(p => p.textContent).join('|')", in: webView)
                == "T:Main menu|T:Main menu|T:Main menu|T:Main menu|T:Main menu|T:Something else")
    }

    @Test func hiddenAndFarAwayTextWaitsUntilScrolledTo() async throws {
        let webView = try await load("""
        <html><body style="margin:0"><p id="near">Right here</p>
        <div style="display:none"><p id="hidden">Hidden menu</p></div>
        <div style="height:5000px"></div><p id="far">Far below</p></body></html>
        """)
        var sent: [String] = []
        var caughtUp = 0
        var stop = false
        let run = Task {
            try await PageTextTranslator(webView: webView).run(translate: { segments in
                sent += segments.map(\.text)
                return Dictionary(uniqueKeysWithValues: segments.map { ($0.id, "T:" + $0.text) })
            }, isCancelled: { stop }, caughtUp: { caughtUp += 1 }, keepsWatching: true)
        }
        for _ in 0..<100 where caughtUp == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(sent == ["Right here"])
        #expect(try await js("document.getElementById('far').textContent", in: webView) == "Far below")
        #expect(try await js("document.getElementById('hidden').textContent", in: webView) == "Hidden menu")

        _ = try await webView.evaluateJavaScript("window.scrollTo(0, document.body.scrollHeight); 0")
        for _ in 0..<150 where try await js("document.getElementById('far').textContent", in: webView) == "Far below" {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try await js("document.getElementById('far').textContent", in: webView) == "T:Far below")
        #expect(caughtUp == 2)
        stop = true
        _ = try? await run.value
        #expect(sent == ["Right here", "Far below"])
    }

    @Test func batchesSplitAtTheByteLimit() async throws {
        let paragraphs = (0..<9).map { "<p>\($0)\(String(repeating: "a", count: 999))</p>" }.joined()
        let webView = try await load("<html><body style=\"margin:0;font-size:4px\">\(paragraphs)</body></html>")
        var sizes: [Int] = []
        try await PageTextTranslator(webView: webView, maxBatchBytes: 4_096).run(translate: { segments in
            sizes.append(segments.count)
            return [:]
        })
        #expect(sizes == [4, 4, 1])
    }

    // MARK: Language detection

    static let english = """
    The quick brown fox jumps over the lazy dog. This page explains how to set up your new browser,
    import your bookmarks and keep your tabs organized across several windows.
    """
    static let french = """
    Le navigateur est rapide et léger. Cette page explique comment importer vos favoris, organiser vos
    onglets et garder vos fenêtres bien rangées pendant que vous travaillez.
    """

    @Test func detectsEnglishAndFrenchText() {
        #expect(PageLanguageDetector.detect(declared: nil, text: Self.english)?.languageCode == "en")
        #expect(PageLanguageDetector.detect(declared: nil, text: Self.french)?.languageCode == "fr")
    }

    @Test func trustsTheDeclaredLanguageOnlyWhenTheTextAgrees() {
        // Agrees: the declared value (with its region) wins.
        #expect(PageLanguageDetector.detect(declared: "en_GB", text: Self.english)?.maximalIdentifier
                == Locale.Language(identifier: "en-GB").maximalIdentifier)
        // A template's leftover lang="en" on a French page is ignored.
        #expect(PageLanguageDetector.detect(declared: "en", text: Self.french)?.languageCode == "fr")
    }

    @Test func tooLittleTextIsNotGuessed() {
        #expect(PageLanguageDetector.detect(declared: "fr", text: "OK") == nil)
        #expect(PageLanguageDetector.detect(declared: nil, text: "   ") == nil)
    }

    @Test func detectsLanguageOfRealPages() async throws {
        let model = PageTranslationModel()
        let english = try await load("<html lang='en'><body><p>\(Self.english)</p></body></html>")
        let french = try await load("<html><body><p>\(Self.french)</p><script>var x = 'hello world';</script></body></html>")
        #expect(await model.detectLanguage(in: english)?.languageCode == "en")
        #expect(await model.detectLanguage(in: french)?.languageCode == "fr")
    }

    @Test func sameLanguageComparison() {
        #expect(PageLanguageDetector.isSameLanguage(Locale.Language(identifier: "en-US"), Locale.Language(identifier: "en-GB")))
        #expect(!PageLanguageDetector.isSameLanguage(Locale.Language(identifier: "en"), Locale.Language(identifier: "fr")))
        #expect(!PageLanguageDetector.isSameLanguage(Locale.Language(identifier: "zh-Hans"), Locale.Language(identifier: "zh-Hant")))
    }

    // MARK: Model

    @Test func modelStartsIdleAndNeverOffersTheTargetLanguage() async throws {
        let model = PageTranslationModel()
        model.targetLanguage = Locale.Language(identifier: "en-US")
        let webView = try await load(Self.page)
        #expect(model.state(for: webView) == .idle)
        #expect(await model.canTranslate(from: Locale.Language(identifier: "en-GB")) == false)
        model.reset(webView)
        #expect(model.state(for: webView) == .idle)
    }

    @Test func modelDoesNotKeepWebViewsAlive() async throws {
        let model = PageTranslationModel()
        weak var weakWebView: WKWebView?
        do {
            let webView = try await load(Self.page)
            weakWebView = webView
            _ = model.state(for: webView)
            model.showOriginal(webView)
            model.reset(webView)
        }
        for _ in 0..<50 where weakWebView != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(weakWebView == nil)
    }
}
