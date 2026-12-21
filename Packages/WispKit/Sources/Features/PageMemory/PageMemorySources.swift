import Foundation

extension PageMemoryScripts {
    /// Keeps what's typed into text fields, textareas and editable areas, a moment after typing stops. Passwords,
    /// card numbers, one-time codes, search boxes and anything marked `autocomplete=off` are skipped here and again
    /// in Swift (`TypedTextPolicy`). A sent form, or a chat box that empties after Enter, drops its drafts.
    static let typedTextSource = #"""
    (() => {
      if (window.__wispTyped) return;
      const post = m => { try { window.webkit.messageHandlers.wispPageMemory.postMessage(m); } catch (e) {} };
      const SKIP = new Set(["password", "hidden", "file", "email", "tel", "number", "date", "datetime-local", "month",
        "week", "time", "color", "range", "checkbox", "radio", "submit", "button", "image", "reset", "search", "url"]);
      const SECRET = /pass|pwd|otp|one-?time|2fa|mfa|totp|verif|cvv|cvc|csc|card|cc-?num|iban|ssn|secret|token|\bpin\b|captcha/i;
      const rootOf = el => { let r = el; while (r.parentElement && r.parentElement.isContentEditable) r = r.parentElement; return r; };
      const target = el => {
        if (!(el instanceof Element)) return null;
        if (el.isContentEditable) return rootOf(el);
        if (el.tagName === "TEXTAREA") return el;
        if (el.tagName === "INPUT" && !SKIP.has((el.getAttribute("type") || "text").toLowerCase())) return el;
        return null;
      };
      const autocompleteOf = el => (el.getAttribute("autocomplete") || "").toLowerCase();
      const sensitive = el => {
        if (/\boff\b|one-time-code|\bcc-|password/.test(autocompleteOf(el))) return true;
        if (el.closest('[autocomplete="off"]')) return true;
        return SECRET.test([el.name, el.id, el.getAttribute("aria-label"), el.getAttribute("placeholder")].join(" "));
      };
      const keyFor = el => {
        if (el.id && document.querySelectorAll("#" + CSS.escape(el.id)).length === 1) return "#" + CSS.escape(el.id);
        const tag = el.tagName.toLowerCase();
        if (el.name) {
          const selector = tag + '[name="' + CSS.escape(el.name) + '"]';
          if (document.querySelectorAll(selector).length === 1) return selector;
        }
        const parts = [];
        let node = el;
        while (node && node !== document.body && parts.length < 10) {
          if (node.id) { parts.unshift("#" + CSS.escape(node.id)); break; }
          const parent = node.parentElement;
          if (!parent) break;
          const same = [...parent.children].filter(c => c.tagName === node.tagName);
          parts.unshift(node.tagName.toLowerCase() + (same.length > 1 ? ":nth-of-type(" + (same.indexOf(node) + 1) + ")" : ""));
          node = parent;
        }
        return parts.join(" > ");
      };
      const labelFor = el => ((el.getAttribute("aria-label") || el.getAttribute("placeholder")
        || (el.labels && el.labels[0] && el.labels[0].innerText) || el.name || "") + "").trim().slice(0, 60);
      const textOf = el => (el.isContentEditable ? el.innerText : el.value) || "";
      const timers = new Map();
      const seen = new Set();
      const send = el => {
        clearTimeout(timers.get(el));
        timers.delete(el);
        if (!el.isConnected || sensitive(el)) return;
        const text = textOf(el);
        if (text.trim()) seen.add(el); else seen.delete(el);
        post({ kind: "typed", field: keyFor(el), label: labelFor(el), text,
               type: el.isContentEditable ? "contenteditable" : (el.getAttribute("type") || el.tagName).toLowerCase(),
               autocomplete: autocompleteOf(el), name: el.name || "", id: el.id || "" });
      };
      addEventListener("input", e => {
        if (!e.isTrusted) return;
        const el = target(e.target);
        if (!el || sensitive(el)) return;
        clearTimeout(timers.get(el));
        timers.set(el, setTimeout(() => send(el), 800));
      }, true);
      // Chat boxes empty themselves after sending without a form: check a moment after Enter or a click.
      const recheck = () => setTimeout(() => {
        for (const el of [...seen]) if (!el.isConnected || !textOf(el).trim()) { seen.delete(el); if (el.isConnected) send(el); }
      }, 700);
      addEventListener("keydown", e => { if (e.key === "Enter" && !e.shiftKey && seen.size) recheck(); }, true);
      addEventListener("click", () => { if (seen.size) recheck(); }, true);
      const flush = () => { for (const el of [...timers.keys()]) send(el); };
      addEventListener("pagehide", flush, true);
      document.addEventListener("visibilitychange", () => { if (document.hidden) flush(); }, true);
      addEventListener("submit", e => {
        const form = e.target;
        if (!(form instanceof HTMLFormElement)) return;
        const fields = [...form.querySelectorAll("textarea, input, [contenteditable]")].map(target).filter(Boolean);
        for (const el of fields) { clearTimeout(timers.get(el)); timers.delete(el); seen.delete(el); }
        post({ kind: "submitted", fields: fields.map(keyFor) });
      }, true);
      const setValue = (el, text) => {
        if (el.isContentEditable) { el.focus(); document.execCommand("insertText", false, text); return; }
        const proto = el.tagName === "TEXTAREA" ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
        Object.getOwnPropertyDescriptor(proto, "value").set.call(el, text);
        el.dispatchEvent(new Event("input", { bubbles: true }));
        el.dispatchEvent(new Event("change", { bubbles: true }));
      };
      Object.defineProperty(window, "__wispTyped", { value: {
        restore(drafts) {
          let count = 0;
          for (const draft of drafts) {
            let el = null;
            try { el = document.querySelector(draft.field); } catch (e) {}
            el = el && target(el);
            if (!el || textOf(el).trim()) continue;
            setValue(el, draft.text);
            count += 1;
          }
          return count;
        }
      } });
    })();
    """#

    /// Reports how far down a long page you are, a moment after scrolling stops and when the page goes away.
    static let readingSource = #"""
    (() => {
      if (window.__wispReading) return;
      Object.defineProperty(window, "__wispReading", { value: true });
      const post = m => { try { window.webkit.messageHandlers.wispPageMemory.postMessage(m); } catch (e) {} };
      let timer = null, last = -1;
      const report = () => {
        clearTimeout(timer);
        timer = null;
        const height = document.documentElement.scrollHeight, viewport = innerHeight, y = scrollY;
        if (height < viewport * 3 || Math.abs(y - last) < 40) return;
        last = y;
        post({ kind: "scrolled", y, height, viewport });
      };
      addEventListener("scroll", () => { if (!timer) timer = setTimeout(report, 1200); }, { passive: true });
      addEventListener("pagehide", report, true);
      document.addEventListener("visibilitychange", () => { if (document.hidden) report(); }, true);
    })();
    """#

    /// Highlights: H (or the menu) wraps the selection in a <mark>; saved ones are found again by their words with
    /// text-quote anchoring (the same rules as `TextQuoteAnchor`: white space collapsed, the best prefix and suffix
    /// match wins).
    static let highlightsSource = #"""
    (() => {
      if (window.__wispHighlights) return;
      const post = m => { try { window.webkit.messageHandlers.wispPageMemory.postMessage(m); } catch (e) {} };
      const CONTEXT = 32;
      let styled = false, clickedMark = null, postedTarget = "";
      const addStyle = () => {
        if (styled) return;
        styled = true;
        const style = document.createElement("style");
        style.textContent = "mark.wisp-highlight{background:rgba(255,213,0,.42);color:inherit;border-radius:2px;"
          + "-webkit-box-decoration-break:clone;box-decoration-break:clone}"
          + "@media (prefers-color-scheme: dark){mark.wisp-highlight{background:rgba(255,204,0,.36)}}";
        (document.head || document.documentElement).appendChild(style);
      };
      const isSpace = c => c === " " || c === "\n" || c === "\t" || c === "\r" || c === "\f" || c === " ";
      const collapse = s => s.split(/\s+/).filter(Boolean).join(" ");
      const index = () => {
        const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, { acceptNode: n => {
          const p = n.parentElement;
          if (!p) return NodeFilter.FILTER_REJECT;
          const t = p.tagName;
          return t === "SCRIPT" || t === "STYLE" || t === "NOSCRIPT" || t === "TEXTAREA"
            ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT;
        } });
        const chars = [], nodes = [], offsets = [];
        let lastSpace = true;
        while (walker.nextNode()) {
          const node = walker.currentNode, text = node.nodeValue;
          for (let i = 0; i < text.length; i++) {
            const c = text[i];
            if (isSpace(c)) { if (lastSpace) continue; chars.push(" "); lastSpace = true; }
            else { chars.push(c); lastSpace = false; }
            nodes.push(node);
            offsets.push(i);
          }
        }
        return { flat: chars.join(""), nodes, offsets };
      };
      const commonPrefix = (a, b) => { let i = 0; while (i < a.length && i < b.length && a[i] === b[i]) i++; return i; };
      const commonSuffix = (a, b) => { let i = 0; while (i < a.length && i < b.length && a[a.length - 1 - i] === b[b.length - 1 - i]) i++; return i; };
      const locate = (quote, idx) => {
        const exact = collapse(quote.exact), prefix = collapse(quote.prefix || ""), suffix = collapse(quote.suffix || "");
        if (!exact) return null;
        let best = null, at = idx.flat.indexOf(exact);
        while (at !== -1) {
          const before = idx.flat.slice(Math.max(0, at - prefix.length - 1), at).replace(/ +$/, "").slice(-prefix.length || 0);
          const after = idx.flat.slice(at + exact.length, at + exact.length + suffix.length + 1).replace(/^ +/, "");
          const score = (prefix ? commonSuffix(before, prefix) : 0) + (suffix ? commonPrefix(after, suffix) : 0);
          if (!best || score > best.score) best = { score, start: at, end: at + exact.length };
          at = idx.flat.indexOf(exact, at + 1);
        }
        return best;
      };
      const wrap = (idx, start, end, id) => {
        const range = document.createRange();
        range.setStart(idx.nodes[start], idx.offsets[start]);
        range.setEnd(idx.nodes[end - 1], idx.offsets[end - 1] + 1);
        const root = range.commonAncestorContainer.nodeType === 1 ? range.commonAncestorContainer : range.commonAncestorContainer.parentNode;
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        const pieces = [];
        while (walker.nextNode()) if (range.intersectsNode(walker.currentNode)) pieces.push(walker.currentNode);
        if (root.nodeType === 3) pieces.push(root);
        addStyle();
        let made = 0;
        for (const node of pieces) {
          const from = node === range.startContainer ? range.startOffset : 0;
          const to = node === range.endContainer ? range.endOffset : node.length;
          if (from >= to || !node.nodeValue.slice(from, to).trim()) continue;
          const tag = node.parentElement && node.parentElement.tagName;
          if (tag === "SCRIPT" || tag === "STYLE" || tag === "NOSCRIPT" || tag === "TEXTAREA") continue;
          let piece = node;
          if (from > 0) piece = piece.splitText(from);
          if (to - from < piece.length) piece.splitText(to - from);
          const mark = document.createElement("mark");
          mark.className = "wisp-highlight";
          mark.dataset.wispId = id;
          piece.parentNode.insertBefore(mark, piece);
          mark.appendChild(piece);
          made += 1;
        }
        return made > 0;
      };
      const remove = id => {
        for (const mark of document.querySelectorAll('mark.wisp-highlight[data-wisp-id="' + id + '"]')) {
          const parent = mark.parentNode;
          while (mark.firstChild) parent.insertBefore(mark.firstChild, mark);
          parent.removeChild(mark);
          parent.normalize();
        }
      };
      const quoteOfSelection = () => {
        const selection = getSelection();
        if (!selection || selection.isCollapsed || !selection.rangeCount) return null;
        const range = selection.getRangeAt(0);
        const exact = collapse(range.toString());
        if (exact.length < 2 || exact.length > 4000) return null;
        const before = document.createRange();
        before.setStart(document.body, 0);
        before.setEnd(range.startContainer, range.startOffset);
        const after = document.createRange();
        after.setStart(range.endContainer, range.endOffset);
        after.setEnd(document.body, document.body.childNodes.length);
        return { exact, prefix: collapse(before.toString()).slice(-CONTEXT), suffix: collapse(after.toString()).slice(0, CONTEXT) };
      };
      const highlightSelection = () => {
        const quote = quoteOfSelection();
        if (!quote) return false;
        const idx = index();
        const found = locate(quote, idx);
        if (!found) return false;
        const id = crypto.randomUUID().toUpperCase();
        if (!wrap(idx, found.start, found.end, id)) return false;
        getSelection().removeAllRanges();
        post({ kind: "highlighted", id, exact: quote.exact, prefix: quote.prefix, suffix: quote.suffix });
        return true;
      };
      const editing = () => {
        const a = document.activeElement;
        return a && (a.isContentEditable || a.tagName === "INPUT" || a.tagName === "TEXTAREA" || a.tagName === "SELECT");
      };
      addEventListener("keydown", e => {
        if (!e.isTrusted || e.metaKey || e.ctrlKey || e.altKey || (e.key !== "h" && e.key !== "H") || editing()) return;
        if (highlightSelection()) { e.preventDefault(); e.stopPropagation(); }
      }, true);
      addEventListener("contextmenu", e => {
        clickedMark = e.target instanceof Element ? e.target.closest("mark.wisp-highlight") : null;
        // Tell Wisp before the menu opens, so it can offer Remove Highlight.
        const id = clickedMark ? clickedMark.dataset.wispId : "";
        if (id || postedTarget) post({ kind: "menuTarget", id });
        postedTarget = id;
      }, true);
      Object.defineProperty(window, "__wispHighlights", { value: {
        show(list) {
          let found = 0;
          for (const item of list) {
            if (document.querySelector('mark.wisp-highlight[data-wisp-id="' + item.id + '"]')) { found += 1; continue; }
            const idx = index();
            const at = locate(item, idx);
            if (at && wrap(idx, at.start, at.end, item.id)) found += 1;
          }
          return found;
        },
        highlightSelection,
        clicked() { return !!(clickedMark && clickedMark.isConnected); },
        removeClicked() {
          if (!clickedMark || !clickedMark.isConnected) return null;
          const id = clickedMark.dataset.wispId;
          remove(id);
          clickedMark = null;
          post({ kind: "unhighlighted", id });
          return id;
        },
        remove,
      } });
    })();
    """#
}
