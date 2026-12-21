import BrowserCore
import WebKit

/// Reads a page's title and main text for the assistant, in a content world of its own so the page can't
/// see or change it. The text is capped; long pages are cut into parts later (`TextChunker`).
@MainActor
public enum PageReader {
    private static let world = WKContentWorld.world(name: "WispAssistant")

    private static let script = """
    const main = document.querySelector('article') || document.querySelector('main') || document.querySelector('[role=main]');
    let text = main ? main.innerText : '';
    if (text.length < 500) { text = document.body ? document.body.innerText : ''; }
    return { title: document.title || '', text: text.slice(0, 60000) };
    """

    @MainActor
    public static func read(_ webView: WKWebView) async -> PageText? {
        guard let result = try? await webView.callAsyncJavaScript(script, contentWorld: world) as? [String: Any],
              let text = result["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return PageText(title: result["title"] as? String ?? webView.title ?? "", url: webView.url, text: trimmed)
    }
}
