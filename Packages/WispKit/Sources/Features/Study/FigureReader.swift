import Foundation
import WebKit

/// Read only the right-clicked diagram or equation, including accessible labels and its own caption.
@MainActor
public enum FigureReader {
    public static func description(at point: CGPoint, in web: WKWebView) async -> String? {
        let scale = web.pageZoom * web.magnification
        let y = web.isFlipped ? point.y : web.bounds.height - point.y
        let script = """
        const hit = document.elementFromPoint(x,y);
        const el = hit?.closest('math, .katex, mjx-container, [role="math"], img, svg, canvas, [role="img"], figure');
        if (!el) return null;
        const parts = [el.getAttribute('aria-label'), el.getAttribute('alt'), el.getAttribute('title'),
          el.querySelector('annotation,desc,title')?.textContent,
          el.closest('figure')?.querySelector('figcaption')?.innerText,
          Array.from(el.querySelectorAll('text')).slice(0,80).map(t=>t.textContent).join(' ')];
        if (el.matches('math,.katex,mjx-container,[role="math"]')) parts.push(el.textContent);
        return [...new Set(parts.filter(Boolean))].join('\\n').slice(0,4000);
        """
        return try? await web.callAsyncJavaScript(script, arguments: ["x": point.x / scale, "y": y / scale],
                                                  contentWorld: .defaultClient) as? String
    }
}
