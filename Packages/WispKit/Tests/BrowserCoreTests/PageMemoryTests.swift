import Foundation
import Testing
@testable import BrowserCore

@Suite("Page memory: typed text, reading spots, highlights, page words")
struct PageMemoryTests {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    // MARK: Page keys

    @Test func pageKeyIgnoresWwwSlashFragmentAndTracking() {
        let a = PageKey.key(for: URL(string: "https://www.example.com/post/?utm_source=x&b=2&a=1#part-2")!)
        let b = PageKey.key(for: URL(string: "https://example.com/post?a=1&b=2")!)
        #expect(a == b)
        #expect(a == "example.com/post?a=1&b=2")
        #expect(PageKey.key(for: URL(string: "https://example.com/")!) == "example.com")
        #expect(PageKey.key(for: URL(string: "file:///tmp/a.html")!) == nil)
    }

    // MARK: Typed text

    @Test func sensitiveFieldsAreNeverKept() {
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "password")))
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "text", autocomplete: "off")))
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "text", autocomplete: "cc-number")))
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "text", autocomplete: "one-time-code")))
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "text", name: "cvv")))
        #expect(TypedTextPolicy.isSensitive(TypedTextField(type: "email")))
        #expect(!TypedTextPolicy.isSensitive(TypedTextField(type: "textarea", name: "comment")))
        #expect(!TypedTextPolicy.isSensitive(TypedTextField(type: "contenteditable")))
    }

    @Test func draftsSkipShortAndSecretLookingText() {
        var drafts = TypedTextDrafts()
        drafts.save(page: "p", field: "a", label: "", text: "hi", at: now)
        drafts.save(page: "p", field: "b", label: "", text: "4111 1111 1111 1111", at: now)
        drafts.save(page: "p", field: "c", label: "", text: "123456", at: now)
        #expect(drafts.isEmpty)
        drafts.save(page: "p", field: "d", label: "Comment", text: "A long thought I don't want to lose", at: now)
        #expect(drafts.drafts(for: "p", now: now).map(\.field) == ["d"])
    }

    @Test func draftsExpireAfterADayAndClearOnSubmit() {
        var drafts = TypedTextDrafts()
        drafts.save(page: "p", field: "a", label: "", text: "First draft of my essay", at: now)
        drafts.save(page: "p", field: "b", label: "", text: "Second field text here", at: now)
        #expect(drafts.drafts(for: "p", now: now.addingTimeInterval(23 * 3600)).count == 2)
        #expect(drafts.drafts(for: "p", now: now.addingTimeInterval(25 * 3600)).isEmpty)
        drafts.remove(page: "p", fields: ["a"])
        #expect(drafts.drafts(for: "p", now: now).map(\.field) == ["b"])
        // Clearing a field (empty text) removes its draft.
        drafts.save(page: "p", field: "b", label: "", text: "", at: now)
        #expect(drafts.isEmpty)
        drafts.save(page: "p", field: "c", label: "", text: "Something worth keeping", at: now)
        let pruned = drafts.prune(now: now.addingTimeInterval(2 * 86_400))
        #expect(pruned)
        #expect(drafts.isEmpty)
    }

    @Test func draftSummaryCountsWords() {
        let one = TypedTextDraft(page: "p", field: "a", label: "", text: "three whole words", saved: now)
        #expect(TypedTextDrafts.summary(of: [one]) == "Put back what you typed? (3 words)")
        #expect(TypedTextDrafts.summary(of: [one, one]) == "Put back what you typed in 2 fields?")
    }

    // MARK: Reading positions

    @Test func readingPositionsOnlyForLongPagesInTheMiddle() {
        var positions = ReadingPositions()
        // Short page: nothing kept.
        let short = positions.record(page: "short", title: "", scrollY: 500, scrollHeight: 1500, viewport: 800, at: now)
        #expect(!short)
        // Long page, 40% through.
        let height = 10_800.0, viewport = 800.0
        let middle = positions.record(page: "long", title: "Essay", scrollY: 0.4 * (height - viewport), scrollHeight: height,
                                      viewport: viewport, at: now)
        #expect(middle)
        #expect(positions.offer(for: "long", now: now)?.percentText == "40%")
        // Reading to the end forgets the spot.
        let finished = positions.record(page: "long", title: "Essay", scrollY: height, scrollHeight: height, viewport: viewport, at: now)
        #expect(finished)
        #expect(positions.offer(for: "long", now: now) == nil)
    }

    @Test func readingPositionsExpireAndStayCapped() {
        var positions = ReadingPositions()
        for index in 0..<(ReadingPositions.maximumEntries + 20) {
            _ = positions.record(page: "p\(index)", title: "", scrollY: 3000, scrollHeight: 10_000, viewport: 800,
                             at: now.addingTimeInterval(Double(index)))
        }
        #expect(positions.offer(for: "p0", now: now) == nil) // the oldest went first
        #expect(positions.offer(for: "p\(ReadingPositions.maximumEntries + 19)", now: now) != nil)
        #expect(positions.offer(for: "p319", now: now.addingTimeInterval(61 * 86_400)) == nil)
    }

    // MARK: Highlights

    @Test func highlightAnchorsAgainAfterTheTextReflows() throws {
        let text = "The mitochondria is the powerhouse of the cell. Later, the cell divides, and the cell grows."
        let range = try #require(text.range(of: "the cell", options: .backwards))
        let quote = TextQuoteAnchor.quote(in: text, range: range)
        // Same words, different white space and an added sentence at the top: still the third "the cell".
        let reflowed = "New intro.\n\nThe mitochondria is the powerhouse of\nthe cell. Later, the  cell divides,\nand the cell grows."
        let found = try #require(TextQuoteAnchor.locate(quote, in: reflowed))
        #expect(reflowed[found] == "the cell")
        #expect(reflowed[found.upperBound...].hasPrefix(" grows"))
    }

    @Test func highlightAnchorReturnsNilWhenWordsAreGone() {
        let quote = TextQuote(exact: "vanished words", prefix: "", suffix: "")
        #expect(TextQuoteAnchor.locate(quote, in: "Nothing like that here.") == nil)
    }

    @Test func highlightsAreGroupedByPageInNotes() throws {
        var notes = NotesFile()
        let url = URL(string: "https://example.com/a")!
        let quote = TextQuote(exact: "important bit", prefix: "an ", suffix: " here")
        let first = Highlight(quote: quote, created: now)
        notes.addHighlight(first, page: "example.com/a", url: url, title: "A", at: now)
        // The same words again aren't added twice.
        notes.addHighlight(Highlight(quote: quote, created: now), page: "example.com/a", url: url, title: "A", at: now)
        notes.addHighlight(Highlight(quote: TextQuote(exact: "other", prefix: "", suffix: ""), created: now),
                           page: "example.com/b", url: URL(string: "https://example.com/b")!, title: "B",
                           at: now.addingTimeInterval(10))
        #expect(notes.pagesWithHighlights.map(\.title) == ["B", "A"])
        #expect(notes.highlights["example.com/a"]?.highlights.count == 1)
        notes.removeHighlight(first.id, page: "example.com/a", at: now)
        #expect(notes.pagesWithHighlights.map(\.title) == ["B"])
        let page = try #require(notes.pagesWithHighlights.first)
        #expect(page.markdown.contains("> other"))
        // Old notes files (without highlights) still load.
        let old = try JSONDecoder().decode(NotesFile.self, from: Data("{}".utf8))
        #expect(old.highlights.isEmpty)
    }

    // MARK: Where did I read that?

    @Test func sensitivePagesAreNeverIndexed() {
        func may(_ string: String, isPrivate: Bool = false, off: Set<String> = []) -> Bool {
            PageTextPolicy.mayIndex(URL(string: string)!, isPrivate: isPrivate, shieldsOffSites: off)
        }
        #expect(may("https://en.wikipedia.org/wiki/Photosynthesis"))
        #expect(may("https://developer.mozilla.org/en-US/docs/Web/CSS/Syntax")) // "syntax" isn't "tax"
        #expect(!may("https://en.wikipedia.org/wiki/Photosynthesis", isPrivate: true))
        #expect(!may("https://mail.google.com/mail/u/0/"))
        #expect(!may("https://secure.chase.com/web/auth"))
        #expect(!may("https://example.com/login"))
        #expect(!may("https://shop.example.com/checkout/step-2"))
        #expect(!may("https://intranet.example.com/page", off: ["example.com"]))
        #expect(!may("http://localhost:3000/"))
        #expect(!may("http://192.168.1.1/"))
    }

    @Test func indexableTextNeedsEnoughWords() {
        #expect(PageTextPolicy.indexableText("Too short.") == nil)
        let long = String(repeating: "word ", count: 20_000)
        #expect(PageTextPolicy.indexableText(long)?.count == PageTextPolicy.maximumCharacters)
    }

    @Test func pageWordsAreSearchableAndCleared() async throws {
        let db = try LibraryDatabase(url: nil)
        let url = URL(string: "https://example.com/biology")!
        let body = "Cells make energy in the mitochondria through cellular respiration. " + String(repeating: "Filler text. ", count: 30)
        try await db.indexPageText(url: url, title: "Biology notes", body: body, at: now)
        // Indexing the same page again replaces it.
        try await db.indexPageText(url: url, title: "Biology notes", body: body, at: now)
        #expect(try await db.pageTextCount() == 1)
        let hits = try await db.searchPageText("mitochondria respiration")
        #expect(hits.map(\.url) == [url])
        let match = try #require(hits.first)
        #expect(match.snippetParts.contains { $0.isMatch && $0.text.lowercased() == "mitochondria" })
        #expect(!match.plainSnippet.contains("\u{2}"))
        // Stemmed: "respire" finds nothing odd, "respirations" finds the page.
        #expect(try await db.searchPageText("respirations").count == 1)
        // Odd input doesn't break the query.
        #expect(try await db.searchPageText("\"unbalanced OR (").isEmpty)
        // Clearing history clears page words too.
        try await db.clearHistory(since: nil)
        #expect(try await db.pageTextCount() == 0)
    }
}
