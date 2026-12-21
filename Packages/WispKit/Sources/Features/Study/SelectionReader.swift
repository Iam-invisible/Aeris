import AppKit
import WebKit

/// What's selected on a page, and where, for "Explain simply". Read in a content world of Wisp's own, so the
/// page can't see or change it.
public struct PageSelection: Equatable, Sendable {
    public var text: String
    /// Where the selection is, in the web view's own coordinates (points, top-left origin, like the page).
    public var rect: CGRect
}

@MainActor
public enum SelectionReader {
    static let world = WKContentWorld.world(name: "wisp.study")

    static let script = """
    const selection = window.getSelection();
    if (!selection || selection.isCollapsed || !selection.rangeCount) return null;
    const text = selection.toString();
    const range = selection.getRangeAt(0);
    let rect = range.getBoundingClientRect();
    // A selection across blocks can report an empty box; its first line's box still says where it starts.
    if (!rect.width && !rect.height) { const rects = range.getClientRects(); if (rects.length) rect = rects[0]; }
    return { text, x: rect.left, y: rect.top, width: rect.width, height: rect.height, viewport: window.innerWidth };
    """

    /// The main frame's selected text and its box, or nil when nothing is selected.
    public static func read(_ webView: WKWebView) async -> PageSelection? {
        guard let result = try? await webView.callAsyncJavaScript(script, contentWorld: world) as? [String: Any],
              let text = result["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        func number(_ key: String) -> CGFloat { CGFloat((result[key] as? NSNumber)?.doubleValue ?? 0) }
        // CSS pixels to points: the page's zoom and pinch magnification both show in the viewport's width.
        let viewport = number("viewport")
        let scale = viewport > 0 && webView.bounds.width > 0 ? webView.bounds.width / viewport : 1
        let rect = CGRect(x: number("x") * scale, y: number("y") * scale, width: number("width") * scale, height: number("height") * scale)
        return PageSelection(text: text, rect: rect)
    }

    /// `rect` (from `read`) in the window's content, top-left origin, for placing a card next to the selection.
    public static func windowRect(of rect: CGRect, in webView: WKWebView) -> CGRect? {
        guard let window = webView.window, let content = window.contentView else { return nil }
        let local = webView.isFlipped ? rect : CGRect(x: rect.minX, y: webView.bounds.height - rect.maxY,
                                                      width: rect.width, height: rect.height)
        // Keep it on the visible part of the page (a selection scrolled half out of view).
        let visible = local.intersection(webView.bounds)
        let inContent = content.convert(visible.isNull ? local : visible, from: webView)
        return content.isFlipped ? inContent : CGRect(x: inContent.minX, y: content.bounds.height - inContent.maxY,
                                                      width: inContent.width, height: inContent.height)
    }
}
