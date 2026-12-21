import Foundation
import WebKit

/// Runs Mozilla's Readability on a page. Everything runs in Reader's own content world, so the page can't
/// see or interfere with it, and only when asked: nothing is injected into pages ahead of time.
@MainActor
public enum ReaderExtractor {
    public enum Failure: LocalizedError {
        case notAnArticle
        public var errorDescription: String? { "This page doesn't look like an article." }
    }

    static let world = WKContentWorld.world(name: "WispReader")

    /// Readability's quick check (a few milliseconds): does the page look like an article?
    public static func isReaderable(_ webView: WKWebView) async -> Bool {
        await estimatedMinutes(webView) != nil
    }

    /// Return only the estimate from Reader's existing isolated probe. No extra page round trip.
    public static func estimatedMinutes(_ webView: WKWebView) async -> Int? {
        guard let source = ReaderResources.readerableSource else { return nil }
        let script = source + "\n;" + """
        (() => {
          if (!isProbablyReaderable(document, { minContentLength: 140, minScore: 20 })) return 0;
          const root = document.querySelector('article') || document.querySelector('main') || document.body;
          return Math.max(1, Math.round((root?.textContent?.length || 0) / 1400));
        })()
        """
        guard let value = try? await webView.evaluateJavaScript(script, in: nil, contentWorld: world) as? Int,
              value > 0 else { return nil }
        return value
    }

    /// Removed from the copy of the page before Readability reads it: boxes and links that read badly as
    /// plain text (Wikipedia's infoboxes and timelines, navigation boxes, "edit" links, "jump to" links).
    static let clutter = [".mw-editsection", ".infobox", ".navbox", ".vertical-navbox", ".sidebar",
                          ".mw-jump-link", ".noprint", ".metadata", ".hatnote", ".sistersitebox",
                          "[role=navigation]", "[aria-hidden=true]"].joined(separator: ", ")

    /// Fewer characters of text than this isn't worth a Reader view (same as the readerable check).
    static let minimumLength = 140

    /// The page's article, or `Failure.notAnArticle`.
    public static func extract(from webView: WKWebView) async throws -> ReaderArticle {
        guard let source = ReaderResources.readabilitySource else { throw Failure.notAnArticle }
        let script = source + """
        
        ;(() => {
          const doc = document.cloneNode(true);
          // Page furniture Readability keeps on some big sites (Wikipedia's infoboxes, nav boxes, "edit" links).
          doc.querySelectorAll('\(clutter)').forEach((el) => el.remove());
          const article = new Readability(doc, { charThreshold: 400 }).parse();
          return article ? JSON.stringify(article) : null;
        })();
        """
        guard let json = try await webView.evaluateJavaScript(script, in: nil, contentWorld: world) as? String,
              let data = json.data(using: .utf8),
              let article = try? JSONDecoder().decode(ReaderArticle.self, from: data),
              !article.content.isEmpty, article.length >= minimumLength else { throw Failure.notAnArticle }
        return article
    }
}

/// The bundled Readability scripts, read from disk the first time they're needed.
enum ReaderResources {
    static let readabilitySource: String? = load("Readability")
    static let readerableSource: String? = load("Readability-readerable")

    private static func load(_ name: String) -> String? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "js") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}
