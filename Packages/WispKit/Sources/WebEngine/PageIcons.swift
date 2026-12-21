import BrowserCore
import WebKit

/// Read the site-provided icon alternatives from the page already open in the tab.
@MainActor
enum PageIcons {
    static func candidates(in webView: WKWebView, for page: URL) async -> [URL] {
        let script = """
        return Array.from(document.querySelectorAll(
          'link[rel~="icon" i][href],link[rel~="apple-touch-icon" i][href],link[rel~="apple-touch-icon-precomposed" i][href]'
        )).slice(0, 32).filter(l => !l.media || matchMedia(l.media).matches)
          .map(l => [l.href, l.sizes.value, l.type, l.rel]);
        """
        let links = try? await webView.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient)
        let sources = (links as? [[String]] ?? []).compactMap { item -> SiteIconSource? in
            guard item.count == 4 else { return nil }
            return SiteIconSource(href: item[0], sizes: item[1], type: item[2], rel: item[3])
        }
        return SiteIconSource.candidates(for: page, declared: sources)
    }
}
