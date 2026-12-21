import BrowserCore
import WebKit

/// Generic element hiding without a per-tab stylesheet (see `GenericHidingIndex`): a small script in its
/// own content world reports the page's class and id names, and the app answers with the few hiding rules
/// that could match, which the script adds as a `<style>`. New elements are reported as they appear.
public enum ShieldsCosmeticScript {
    public static let name = "wisp.shields.cosmetic"
    static let handlerName = "wispShields"

    /// The page can't see or call into this world, so it can't read the rules or fake requests.
    @MainActor static var world: WKContentWorld { .world(name: "wisp.shields") }

    @MainActor
    public static func make() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    static let source = """
    (() => {
      const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(handlerName);
      if (!handler || window.__wispCosmetic) return;
      window.__wispCosmetic = true;
      const seen = new Set();
      let pending = [], scheduled = false, style = null;
      const note = (token) => { if (!seen.has(token)) { seen.add(token); pending.push(token); } };
      const scan = (el) => {
        if (el.id) note('#' + el.id);
        const list = el.classList;
        if (list) for (let i = 0; i < list.length; i++) note('.' + list[i]);
      };
      const scanTree = (root) => {
        if (!root || root.nodeType !== 1) return;
        scan(root);
        const all = root.querySelectorAll('[id],[class]');
        for (let i = 0; i < all.length; i++) scan(all[i]);
      };
      const flush = () => {
        scheduled = false;
        if (!pending.length) return;
        const batch = pending;
        pending = [];
        handler.postMessage(batch).then((css) => {
          if (!css) return;
          if (!style) style = document.createElement('style');
          style.textContent += css;
          if (!style.isConnected) (document.head || document.documentElement).appendChild(style);
        }).catch(() => {});
      };
      scanTree(document.documentElement);
      flush();
      new MutationObserver((records) => {
        for (const record of records) {
          if (record.type === 'attributes') scan(record.target);
          else for (const node of record.addedNodes) scanTree(node);
        }
        if (pending.length && !scheduled) { scheduled = true; setTimeout(flush, 50); }
      }).observe(document.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['id', 'class'] });
    })();
    """
}

/// Answers the cosmetic script from the profile's `GenericHidingIndex`.
@MainActor
final class CosmeticHidingHandler: NSObject, WKScriptMessageHandlerWithReply {
    weak var profile: WebProfile?

    init(profile: WebProfile) {
        self.profile = profile
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let profile, let tokens = message.body as? [String],
              profile.hasShields(userContentController) else {
            replyHandler("", nil)
            return
        }
        let url = message.frameInfo.request.url ?? message.webView?.url
        replyHandler(profile.genericHiding.css(for: tokens.prefix(20_000), on: url), nil)
    }
}
