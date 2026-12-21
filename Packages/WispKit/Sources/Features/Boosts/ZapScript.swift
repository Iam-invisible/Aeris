import Foundation
import WebKit

/// "Zap": click parts of a page to hide them. While it's on, the element under the pointer is outlined;
/// a click hides it and reports a CSS selector for it, which the boost then keeps. Runs in the boosts'
/// content world, so the page can't see or trigger it. Escape (or `stop`) ends it.
@MainActor
public enum ZapScript {
    /// Waits for the next pick: the selector of the element the user clicked (already hidden on the page),
    /// or nil when they pressed Escape, zapping was stopped, or the page went away.
    public static func nextPick(in webView: WKWebView) async -> String? {
        let result = try? await webView.callAsyncJavaScript(pickSource, arguments: [:], in: nil,
                                                             contentWorld: BoostScript.world)
        return result as? String
    }

    /// Ends zapping on the page (the waiting pick returns nil).
    public static func stop(in webView: WKWebView) async {
        _ = try? await webView.evaluateJavaScript("globalThis.__wispZapStop && globalThis.__wispZapStop(); true",
                                                  in: nil, contentWorld: BoostScript.world)
    }

    /// Shows a hidden element again on the open page (Undo in the boost panel).
    public static func unhide(_ selector: String, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript("""
            try { document.querySelectorAll(selector).forEach(el => el.style.removeProperty("display")); } catch (e) {}
            return true;
            """, arguments: ["selector": selector], in: nil, contentWorld: BoostScript.world)
    }

    static let pickSource = """
    if (globalThis.__wispZapStop) globalThis.__wispZapStop();
    return await new Promise((resolve) => {
      const box = document.createElement("div");
      box.style.cssText = "position:fixed;z-index:2147483647;pointer-events:none;border:2px solid #e5484d;" +
        "background:rgba(229,72,77,.12);border-radius:3px;transition:all 60ms ease-out;display:none";
      document.documentElement.appendChild(box);
      let current = null;
      const valid = (id) => /^[A-Za-z][\\w-]*$/.test(id);
      const unique = (sel) => { try { return document.querySelectorAll(sel).length === 1; } catch (e) { return false; } };
      const selectorFor = (el) => {
        if (el.id && valid(el.id) && unique("#" + CSS.escape(el.id))) return "#" + CSS.escape(el.id);
        const parts = [];
        let node = el;
        while (node && node.nodeType === 1 && node !== document.body && node !== document.documentElement) {
          let part = node.localName;
          if (node !== el && node.id && valid(node.id)) { parts.unshift(part + "#" + CSS.escape(node.id)); break; }
          const classes = [...node.classList].filter(c => /^[A-Za-z_-][\\w-]*$/.test(c) && !/\\d{3,}/.test(c)).slice(0, 2);
          if (classes.length) part += "." + classes.map(c => CSS.escape(c)).join(".");
          const parent = node.parentElement;
          if (parent) {
            const same = [...parent.children].filter(c => c.localName === node.localName);
            if (same.length > 1) part += ":nth-of-type(" + (same.indexOf(node) + 1) + ")";
          }
          parts.unshift(part);
          const sel = parts.join(" > ");
          if (unique(sel)) return sel;
          node = parent;
        }
        return parts.join(" > ");
      };
      const move = (e) => {
        const el = e.target;
        if (!(el instanceof Element) || el === document.documentElement || el === document.body) {
          box.style.display = "none"; current = null; return;
        }
        current = el;
        const r = el.getBoundingClientRect();
        Object.assign(box.style, { display: "block", left: r.left + "px", top: r.top + "px",
                                   width: r.width + "px", height: r.height + "px" });
      };
      const swallow = (e) => { e.preventDefault(); e.stopPropagation(); e.stopImmediatePropagation(); };
      const click = (e) => {
        swallow(e);
        const el = current || (e.target instanceof Element ? e.target : null);
        if (!el || el === document.documentElement || el === document.body) return;
        const sel = selectorFor(el);
        el.style.setProperty("display", "none", "important");
        finish(sel);
      };
      const key = (e) => { if (e.key === "Escape") { swallow(e); finish(null); } };
      const finish = (value) => {
        document.removeEventListener("mousemove", move, true);
        document.removeEventListener("click", click, true);
        document.removeEventListener("mousedown", swallow, true);
        document.removeEventListener("mouseup", swallow, true);
        document.removeEventListener("keydown", key, true);
        box.remove();
        delete globalThis.__wispZapStop;
        resolve(value);
      };
      globalThis.__wispZapStop = () => finish(null);
      document.addEventListener("mousemove", move, true);
      document.addEventListener("click", click, true);
      document.addEventListener("mousedown", swallow, true);
      document.addEventListener("mouseup", swallow, true);
      document.addEventListener("keydown", key, true);
    });
    """
}
