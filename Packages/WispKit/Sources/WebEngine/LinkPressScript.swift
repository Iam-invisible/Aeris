import Foundation
import WebKit

/// Link peek by long-press: holding the mouse still on a link for half a second opens it in Peek, like ⇧-click.
///
/// A small script in Wisp's own content world (the page can't see or fake it), installed only while the setting
/// is on. It times a plain left press on an http(s) link, gives up when the mouse moves, lifts, scrolls or starts
/// a drag, and after a long press swallows the click that follows so the page itself doesn't also navigate.
public final class LinkPressScript: NSObject, WKScriptMessageHandlerWithReply {
    public static let scriptName = "wisp.linkPress"
    public static let handlerName = "wispLinkPress"
    public static let world = WKContentWorld.world(name: "wisp.linkPress")

    private let pressed: @MainActor (WKWebView, URL) -> Void

    /// - Parameter pressed: the web view whose link was held, and the link.
    public init(pressed: @escaping @MainActor (WKWebView, URL) -> Void) {
        self.pressed = pressed
    }

    public static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        guard message.frameInfo.isMainFrame, let href = message.body as? String, let url = URL(string: href),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
        MainActor.assumeIsolated {
            guard let webView = message.webView else { return }
            pressed(webView, url)
        }
    }

    static let source = #"""
    (() => {
      if (window.__wispLinkPress) return;
      Object.defineProperty(window, "__wispLinkPress", { value: true });
      const HOLD = 500, SLOP = 6;
      let timer = null, start = null, swallowUntil = 0;
      const cancel = () => { if (timer) { clearTimeout(timer); timer = null; } start = null; };
      addEventListener("pointerdown", e => {
        cancel();
        if (!e.isTrusted || e.button !== 0 || e.metaKey || e.shiftKey || e.ctrlKey || e.altKey) return;
        const link = e.target instanceof Element ? e.target.closest("a[href]") : null;
        if (!link || !/^https?:/i.test(link.href)) return;
        start = { x: e.clientX, y: e.clientY };
        const href = link.href;
        timer = setTimeout(() => {
          timer = null;
          swallowUntil = Date.now() + 2000;
          try { window.webkit.messageHandlers.wispLinkPress.postMessage(href); } catch (error) {}
        }, HOLD);
      }, true);
      addEventListener("pointermove", e => {
        if (start && Math.hypot(e.clientX - start.x, e.clientY - start.y) > SLOP) cancel();
      }, true);
      for (const type of ["pointerup", "pointercancel", "dragstart", "scroll", "blur", "contextmenu"]) {
        addEventListener(type, cancel, true);
      }
      addEventListener("click", e => {
        if (Date.now() < swallowUntil) {
          swallowUntil = 0;
          e.preventDefault();
          e.stopImmediatePropagation();
        }
      }, true);
    })();
    """#
}
