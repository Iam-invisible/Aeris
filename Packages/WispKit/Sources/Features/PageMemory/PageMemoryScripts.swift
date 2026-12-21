import BrowserCore
import Foundation
import WebKit

/// What a page tells Wisp through the page-memory scripts.
public enum PageMemoryMessage: Sendable {
    /// A field's text, a moment after typing stopped (empty text means the field was cleared).
    case typed(field: String, label: String, text: String, info: TypedTextField)
    /// A form was sent: its fields' drafts can go.
    case submitted(fields: [String])
    /// How far down the page you are.
    case scrolled(y: Double, height: Double, viewport: Double)
    /// A highlight was made (H, or the menu).
    case highlighted(id: UUID, quote: TextQuote)
    /// A highlight was removed on the page.
    case unhighlighted(id: UUID)
    /// A right-click landed on a highlight (its id), or no longer on one (nil). Arrives before the menu opens.
    case menuTarget(id: UUID?)
}

/// The page scripts for keeping typed text, reading positions and highlights, each installed only while its
/// switch is on. They run in Wisp's own content world, so pages can't see, call or fake them, and report through
/// one message handler.
public final class PageMemoryScripts: NSObject, WKScriptMessageHandlerWithReply {
    public static let world = WKContentWorld.world(name: "wisp.pageMemory")
    public static let handlerName = "wispPageMemory"
    public static let typedTextName = "wisp.typedText"
    public static let readingName = "wisp.readingPosition"
    public static let highlightsName = "wisp.highlights"

    private let received: @MainActor (WKWebView, URL, PageMemoryMessage) -> Void

    /// - Parameter received: the web view, the page's address, and what it said.
    public init(received: @escaping @MainActor (WKWebView, URL, PageMemoryMessage) -> Void) {
        self.received = received
    }

    public static func typedTextScript() -> WKUserScript {
        WKUserScript(source: typedTextSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    public static func readingScript() -> WKUserScript {
        WKUserScript(source: readingSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    public static func highlightsScript() -> WKUserScript {
        WKUserScript(source: highlightsSource, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any], let kind = body["kind"] as? String,
              let parsed = Self.parse(kind, body) else { return }
        MainActor.assumeIsolated {
            guard let webView = message.webView, let url = webView.url else { return }
            received(webView, url, parsed)
        }
    }

    static func parse(_ kind: String, _ body: [String: Any]) -> PageMemoryMessage? {
        func string(_ key: String) -> String { body[key] as? String ?? "" }
        func number(_ key: String) -> Double? { (body[key] as? NSNumber)?.doubleValue }
        switch kind {
        case "typed":
            let field = string("field")
            guard !field.isEmpty else { return nil }
            return .typed(field: field, label: String(string("label").prefix(60)), text: string("text"),
                          info: TypedTextField(type: string("type"), autocomplete: string("autocomplete"),
                                               name: string("name"), id: string("id")))
        case "submitted":
            return .submitted(fields: (body["fields"] as? [String]) ?? [])
        case "scrolled":
            guard let y = number("y"), let height = number("height"), let viewport = number("viewport") else { return nil }
            return .scrolled(y: y, height: height, viewport: viewport)
        case "highlighted":
            guard let id = UUID(uuidString: string("id")), !string("exact").isEmpty else { return nil }
            return .highlighted(id: id, quote: TextQuote(exact: String(string("exact").prefix(4000)),
                                                         prefix: string("prefix"), suffix: string("suffix")))
        case "unhighlighted":
            return UUID(uuidString: string("id")).map { .unhighlighted(id: $0) }
        case "menuTarget":
            return .menuTarget(id: UUID(uuidString: string("id")))
        default:
            return nil
        }
    }

    // MARK: Commands Wisp runs in the page

    /// Puts drafts back into their fields (only fields that are empty now). Returns how many went back.
    @MainActor
    public static func restore(_ drafts: [TypedTextDraft], in webView: WKWebView) async -> Int {
        let list = drafts.map { ["field": $0.field, "text": $0.text] }
        let value = try? await webView.callAsyncJavaScript(
            "return window.__wispTyped ? window.__wispTyped.restore(drafts) : 0",
            arguments: ["drafts": list], contentWorld: world)
        return (value as? Int) ?? 0
    }

    /// Scrolls to a fraction of the page, smoothly.
    @MainActor
    public static func scroll(to fraction: Double, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript("""
            const max = Math.max(document.documentElement.scrollHeight - innerHeight, 0);
            scrollTo({ top: max * fraction, behavior: "smooth" });
            return true;
            """, arguments: ["fraction": fraction], contentWorld: world)
    }

    /// Draws saved highlights on the page. Returns how many were found again.
    @MainActor
    @discardableResult
    public static func show(_ highlights: [Highlight], in webView: WKWebView) async -> Int {
        let list = highlights.map { ["id": $0.id.uuidString, "exact": $0.quote.exact, "prefix": $0.quote.prefix,
                                     "suffix": $0.quote.suffix] }
        let value = try? await webView.callAsyncJavaScript(
            "return window.__wispHighlights ? window.__wispHighlights.show(list) : 0",
            arguments: ["list": list], contentWorld: world)
        return (value as? Int) ?? 0
    }

    /// Highlights the selection (the menu item). Returns false when nothing is selected.
    @MainActor
    public static func highlightSelection(in webView: WKWebView) async -> Bool {
        let value = try? await webView.callAsyncJavaScript(
            "return window.__wispHighlights ? window.__wispHighlights.highlightSelection() : false",
            contentWorld: world)
        return (value as? Bool) ?? false
    }

    /// Removes the highlight under the last right-click, if any. Returns its id.
    @MainActor
    public static func removeClickedHighlight(in webView: WKWebView) async -> UUID? {
        let value = try? await webView.callAsyncJavaScript(
            "return window.__wispHighlights ? window.__wispHighlights.removeClicked() : null", contentWorld: world)
        return (value as? String).flatMap(UUID.init(uuidString:))
    }

    /// Whether the last right-click was on a highlight.
    @MainActor
    public static func clickedHighlight(in webView: WKWebView) async -> Bool {
        let value = try? await webView.callAsyncJavaScript(
            "return !!(window.__wispHighlights && window.__wispHighlights.clicked())", contentWorld: world)
        return (value as? Bool) ?? false
    }

    /// Removes one highlight from the page (it was deleted in Notes).
    @MainActor
    public static func remove(_ id: UUID, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript(
            "if (window.__wispHighlights) window.__wispHighlights.remove(id); return true",
            arguments: ["id": id.uuidString], contentWorld: world)
    }
}
