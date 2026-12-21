import BrowserCore
import Foundation
import WebKit

/// The assistant's hands on a page: lists the page's buttons, links, fields and headings (`PageControl`), and
/// clicks, types or scrolls to one of them once a plan is approved. Runs in a content world of its own, so
/// the page can't see the list or call it. Only the main frame is read; nothing runs until it's asked for.
@MainActor
public enum PageActionsScript {
    static let world = WKContentWorld.world(name: "WispPageActions")

    /// How a page step went.
    public enum Outcome: String, Sendable, Equatable {
        case done
        /// The page changed (or navigated) since the list was made, so the control isn't there any more.
        case gone
        case disabled
        /// A password or card field: never typed into.
        case refused
    }

    /// The page's controls, or nil if the page can't be read (still loading, or not a web page).
    public static func controls(in webView: WKWebView) async -> [PageControl]? {
        guard let json = try? await webView.callAsyncJavaScript(snapshotSource, arguments: [:], in: nil,
                                                                 contentWorld: world) as? String,
              let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode([PageControl].self, from: data)
    }

    public static func click(_ control: PageControl, in webView: WKWebView) async -> Outcome {
        await perform(["op": "click", "ref": control.ref, "label": control.label], in: webView)
    }

    public static func fill(_ control: PageControl, text: String, submit: Bool, in webView: WKWebView) async -> Outcome {
        guard !control.isPrivateField else { return .refused }
        return await perform(["op": "fill", "ref": control.ref, "label": control.label, "text": text, "submit": submit],
                             in: webView)
    }

    public static func scroll(to control: PageControl, in webView: WKWebView) async -> Outcome {
        await perform(["op": "scroll", "ref": control.ref, "label": control.label], in: webView)
    }

    private static func perform(_ arguments: [String: Any], in webView: WKWebView) async -> Outcome {
        let result = try? await webView.callAsyncJavaScript(performSource, arguments: arguments, in: nil, contentWorld: world)
        return (result as? String).flatMap(Outcome.init(rawValue:)) ?? .gone
    }

    // MARK: Scripts

    /// Shared helpers: what an element is called, whether it's shown, which form it belongs to.
    static let helpers = """
    const clean = (t) => String(t || "").replace(/\\s+/g, " ").trim().slice(0, 100);
    const shown = (el) => {
      const r = el.getBoundingClientRect();
      if (r.width < 1 || r.height < 1) return false;
      const s = getComputedStyle(el);
      if (s.visibility === "hidden" || s.display === "none") return false;
      // Buttons that fade in on hover (a result's Play) are there to press; a see-through field isn't one to type in.
      const field = el.localName === "input" || el.localName === "textarea";
      return !field || parseFloat(s.opacity || "1") > 0.05;
    };
    const onScreen = (el) => {
      const r = el.getBoundingClientRect();
      return r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth;
    };
    const labelOf = (el) => {
      const aria = el.getAttribute("aria-label");
      if (aria && clean(aria)) return clean(aria);
      const by = el.getAttribute("aria-labelledby");
      if (by) {
        const text = by.split(/\\s+/).map(id => document.getElementById(id)).filter(Boolean)
          .map(n => n.innerText || n.textContent).join(" ");
        if (clean(text)) return clean(text);
      }
      if (el.labels && el.labels.length) {
        const text = [...el.labels].map(l => l.innerText || l.textContent).join(" ");
        if (clean(text)) return clean(text);
      }
      const tag = el.localName;
      if (tag === "input" && ["submit", "button", "reset"].includes((el.type || "").toLowerCase()) && clean(el.value))
        return clean(el.value);
      if (tag === "input" || tag === "textarea") {
        return clean(el.placeholder) || clean(el.title) || clean(el.name) || "";
      }
      const text = clean(el.innerText || el.textContent);
      if (text) return text;
      const img = el.querySelector && el.querySelector("img[alt], svg[aria-label], [title]");
      if (img) return clean(img.getAttribute("alt") || img.getAttribute("aria-label") || img.getAttribute("title"));
      return clean(el.title);
    };
    const formRole = (el) => {
      const form = el.form || el.closest("form");
      if (!form) return el.closest("[role=search]") ? "search" : "none";
      if (form.querySelector("input[type=password]")) return "other";
      if (form.getAttribute("role") === "search" || form.closest("[role=search]") || form.querySelector("input[type=search]"))
        return "search";
      const hint = [form.getAttribute("action"), form.id, form.className, form.getAttribute("aria-label"), form.name]
        .join(" ");
      if (/search|query|find/i.test(hint)) return "search";
      const fields = [...form.querySelectorAll("input:not([type=hidden]):not([type=submit]):not([type=button]), textarea, select")];
      if (fields.length === 1 && /^(q|query|search|s|k|keywords?|term)$/i.test(fields[0].name || "")) return "search";
      return "other";
    };
    """

    static let snapshotSource = helpers + """
    const selector = "a[href], button, input:not([type=hidden]), textarea, select, summary, " +
      "[role=button], [role=link], [role=checkbox], [role=switch], [role=tab], [role=menuitem], [role=searchbox], " +
      "[role=textbox], [contenteditable=''], [contenteditable=true], h1, h2, h3, h4, [role=heading]";
    const els = [];
    const out = [];
    for (const el of document.querySelectorAll(selector)) {
      if (els.length >= 600) break;
      if (!shown(el)) continue;
      const tag = el.localName;
      const role = (el.getAttribute("role") || "").toLowerCase();
      const type = (el.getAttribute("type") || "").toLowerCase();
      let kind;
      if (/^h[1-4]$/.test(tag) || role === "heading") kind = "section";
      else if (tag === "select") kind = "choice";
      else if ((tag === "input" && ["checkbox", "radio"].includes(type)) || role === "checkbox" || role === "switch") kind = "checkbox";
      else if (tag === "input" && ["submit", "button", "reset", "image"].includes(type)) kind = "button";
      else if (tag === "input" || tag === "textarea" || role === "searchbox" || role === "textbox" || el.isContentEditable) kind = "field";
      else if (tag === "a" || role === "link") kind = "link";
      else kind = "button";
      const label = labelOf(el);
      if (!label && kind !== "field") continue;
      const isSubmit = (tag === "button" && !!el.form && (type === "" || type === "submit")) ||
        (tag === "input" && ["submit", "image"].includes(type));
      out.push({
        ref: els.length, kind, label,
        inputType: kind === "field" ? (tag === "input" ? (el.type || "text").toLowerCase() : (tag === "textarea" ? "textarea" : "text")) : null,
        autocomplete: el.getAttribute("autocomplete"),
        name: el.getAttribute("name") || el.id || null,
        form: ["field", "button", "checkbox", "choice"].includes(kind) ? formRole(el) : "none",
        isSubmit,
        href: tag === "a" ? el.href : null,
        isFocused: document.activeElement === el,
        isOnScreen: onScreen(el),
      });
      els.push(new WeakRef(el));
    }
    globalThis.__wispActionEls = els;
    return JSON.stringify(out);
    """

    static let performSource = helpers + """
    const el = (globalThis.__wispActionEls || [])[ref]?.deref();
    if (!el || !el.isConnected || labelOf(el) !== label) return "gone";
    const flash = () => {
      const r = el.getBoundingClientRect();
      const ring = document.createElement("div");
      ring.style.cssText = "position:fixed;z-index:2147483647;pointer-events:none;border-radius:8px;" +
        "box-shadow:0 0 0 2px rgba(255,255,255,.95),0 0 0 4px rgba(17,17,17,.55);transition:opacity .5s ease-out;" +
        `left:${r.left - 4}px;top:${r.top - 4}px;width:${r.width + 8}px;height:${r.height + 8}px`;
      document.documentElement.appendChild(ring);
      setTimeout(() => { ring.style.opacity = "0"; }, 700);
      setTimeout(() => ring.remove(), 1300);
    };
    const smooth = !matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (op === "scroll") {
      el.scrollIntoView({ behavior: smooth ? "smooth" : "auto", block: "start" });
      setTimeout(flash, smooth ? 450 : 0);
      return "done";
    }
    el.scrollIntoView({ behavior: "auto", block: "center" });
    if (el.disabled || el.getAttribute("aria-disabled") === "true") return "disabled";
    flash();
    if (op === "click") {
      if (typeof el.focus === "function") el.focus({ preventScroll: true });
      el.click();
      return "done";
    }
    if (op === "fill") {
      const type = (el.getAttribute("type") || "").toLowerCase();
      const auto = (el.getAttribute("autocomplete") || "").toLowerCase();
      if (type === "password" || auto.startsWith("cc-") || auto.includes("password") || auto.includes("one-time-code"))
        return "refused";
      el.focus({ preventScroll: true });
      if (el.isContentEditable) {
        el.textContent = text;
        el.dispatchEvent(new InputEvent("input", { bubbles: true, inputType: "insertText", data: text }));
      } else {
        // The prototype's setter, so pages built with React and the like see the change.
        const proto = el.localName === "textarea" ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto, "value").set.call(el, text);
        el.dispatchEvent(new InputEvent("input", { bubbles: true, inputType: "insertText", data: text }));
        el.dispatchEvent(new Event("change", { bubbles: true }));
      }
      if (submit) {
        const form = el.form || el.closest("form");
        if (form) {
          if (typeof form.requestSubmit === "function") form.requestSubmit(); else form.submit();
        } else {
          for (const type of ["keydown", "keypress", "keyup"]) {
            el.dispatchEvent(new KeyboardEvent(type, { key: "Enter", code: "Enter", keyCode: 13, which: 13, bubbles: true }));
          }
        }
      }
      return "done";
    }
    return "gone";
    """
}
