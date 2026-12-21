import Foundation
import WebKit

/// Reads a page's readable text once, for "Where did I read that?": the article or main content when the page
/// marks one, else the body, without scripts or hidden parts. Runs in Wisp's own
/// content world on demand (after you've stayed on a page for 20 seconds), so nothing is installed in pages.
@MainActor
public enum PageTextReader {
    public static func text(of webView: WKWebView) async -> (title: String, text: String)? {
        let script = """
        const main = [...document.querySelectorAll("article, main, [role=main]")]
          .sort((a, b) => b.innerText.length - a.innerText.length)[0];
        const root = main && main.innerText.length > 400 ? main : document.body;
        if (!root) return null;
        // innerText follows the layout, so hidden parts are left out and blocks stay separate words.
        const text = (root.innerText || "").slice(0, 200000);
        return { title: document.title || "", text };
        """
        guard let value = try? await webView.callAsyncJavaScript(script, contentWorld: PageMemoryScripts.world),
              let dict = value as? [String: Any], let text = dict["text"] as? String else { return nil }
        return (dict["title"] as? String ?? "", text)
    }
}
