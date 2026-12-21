import Foundation
import WebKit

/// One "translate this page" request, from the language check until the last batch is written back.
/// The model keeps at most one current job; starting another (or "Show original") cancels it.
/// Only weak references to the web view, so a closed tab is never kept alive by a running job.
@MainActor
final class PageTranslationJob {
    let key: ObjectIdentifier
    private(set) weak var webView: WKWebView?
    var source: Locale.Language?
    let target: Locale.Language
    /// Set when the pair is supported but not downloaded yet: the session asks macOS to download it first.
    var needsDownload = false
    private(set) var isCancelled = false
    /// The language check (and, on macOS 26+, a direct run with an installed-language session).
    var task: Task<Void, Never>?
    /// Set once text is being collected and translated, so a cancel can restore the page.
    var translator: PageTextTranslator?

    init(webView: WKWebView, source: Locale.Language?, target: Locale.Language) {
        key = ObjectIdentifier(webView)
        self.webView = webView
        self.source = source
        self.target = target
    }

    func cancel() {
        isCancelled = true
        task?.cancel()
    }
}
