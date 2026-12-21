import WebKit

/// Translates one page in place: collect the text, then translate what's in and near the view a batch at
/// a time, writing each batch back as soon as it's done, and more as the page scrolls. The actual translation is a closure, so this runs (and is tested) without the
/// Translation framework. It keeps only a weak reference to the web view; if the tab closes mid-way the
/// run stops with `CancellationError`.
@MainActor
final class PageTextTranslator {
    /// Takes a batch, returns translations keyed by segment id. Missing ids are left as they are.
    typealias Translate = @MainActor ([PageTextSegment]) async throws -> [String: String]

    private weak var webView: WKWebView?
    let maxBatchCount: Int
    let maxBatchBytes: Int

    /// About six seconds of on-device translation per batch, so the page keeps visibly moving.
    static let defaultMaxCount = 24
    static let defaultMaxBytes = 4_096

    init(webView: WKWebView, maxBatchCount: Int = defaultMaxCount, maxBatchBytes: Int = defaultMaxBytes) {
        self.webView = webView
        self.maxBatchCount = maxBatchCount
        self.maxBatchBytes = maxBatchBytes
    }

    /// Convenience for a translator that maps strings to strings in order (tests, simple engines).
    static func ordered(_ translate: @escaping @MainActor ([String]) async throws -> [String]) -> Translate {
        { segments in
            let output = try await translate(segments.map(\.text))
            var result: [String: String] = [:]
            for (segment, text) in zip(segments, output) { result[segment.id] = text }
            return result
        }
    }

    /// The first batch is small, so the page starts changing within a second or two (on-device translation
    /// takes roughly a quarter of a second per piece of text on an M1).
    static let firstBatchCount = 12
    /// Text this far below (or above) the view is translated (after what's in view) before you scroll to it.
    static let lookAhead: Double = 600
    /// How often a translated page is checked for text that scrolled near or appeared.
    static let watchInterval: Duration = .milliseconds(700)

    /// Translates the text in and near the view, a batch at a time, and writes each batch back as soon as
    /// it's done. Returns how many text pieces were written back.
    /// - Parameters:
    ///   - progress: how much of the text in view is done (0 to 1).
    ///   - caughtUp: called each time everything in view is translated.
    ///   - isVisible: whether the page is on screen; while it isn't, watching pauses (no page wake-ups).
    ///   - keepsWatching: keep going as the page scrolls (until cancelled or the page goes away). When false,
    ///     returns once the text near the view is done; hidden or far-away text is left as it is.
    /// Throws `PageTranslationError.nothingToTranslate` when the page has no translatable text.
    @discardableResult
    func run(translate: Translate, isCancelled: @MainActor () -> Bool = { false },
             progress: @MainActor (Double) -> Void = { _ in }, caughtUp: @MainActor () -> Void = {},
             isVisible: @MainActor () -> Bool = { true }, keepsWatching: Bool = false) async throws -> Int {
        let total = try await PageTranslationScript.collect(in: try liveWebView())
        guard total > 0 else { throw PageTranslationError.nothingToTranslate }
        var applied = 0
        var viewDone = 0
        var isCaughtUp = false
        progress(0)
        func catchUp() {
            guard !isCaughtUp else { return }
            isCaughtUp = true
            caughtUp()
        }
        while true {
            try checkCancelled(isCancelled)
            let count = viewDone == 0 && !isCaughtUp ? min(maxBatchCount, Self.firstBatchCount) : maxBatchCount
            let next = try await PageTranslationScript.pending(in: try liveWebView(), maxCount: count,
                                                                maxBytes: maxBatchBytes, margin: Self.lookAhead)
            if next.items.isEmpty {
                catchUp()
                guard keepsWatching, next.left > 0 else { return applied }
                // Only look for new text while the page is on screen: a hidden tab shouldn't wake its page
                // every 0.7 s. It picks up again as soon as the tab is shown.
                repeat {
                    try await Task.sleep(for: Self.watchInterval)
                    try checkCancelled(isCancelled)
                } while !isVisible()
                continue
            }
            if next.viewSent > 0 { isCaughtUp = false }
            let translations = try await translate(next.items)
            try checkCancelled(isCancelled)
            applied += try await PageTranslationScript.apply(translations, in: try liveWebView())
            viewDone += next.viewSent
            if !isCaughtUp {
                progress(viewDone + next.view == 0 ? 1 : Double(viewDone) / Double(viewDone + next.view))
            }
            if next.view == 0 { catchUp() }
        }
    }

    /// Puts the original text back (no-op when the page wasn't translated or has navigated away).
    func restore() async {
        guard let webView else { return }
        _ = try? await PageTranslationScript.restore(in: webView)
    }

    private func liveWebView() throws -> WKWebView {
        guard let webView else { throw CancellationError() }
        return webView
    }

    private func checkCancelled(_ isCancelled: @MainActor () -> Bool) throws {
        try Task.checkCancellation()
        if isCancelled() || webView == nil { throw CancellationError() }
    }
}
