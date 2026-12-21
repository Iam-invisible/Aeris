import WebKit

/// The page side of translation. It runs in its own content world, so the page can't see the saved
/// originals or call in, and nothing is injected until the user asks for a translation.
///
/// The script walks the main frame's text nodes (and a few text attributes), gives each one an id, and
/// keeps the original text plus its leading/trailing whitespace. Swift sends back the translated core
/// text and the script puts the whitespace back around it. "Show original" writes the saved originals
/// back, so the page ends up exactly as it was.
enum PageTranslationScript {
    /// Isolated from the page's own scripts and from other Wisp worlds. Kept alive once created (lazily, on
    /// first use): WebKit tears a named world down when nothing holds it any more, and the saved originals
    /// go with it.
    @MainActor static let world = WKContentWorld.world(name: "WispTranslate")

    /// Collects the page's text (keeping it in the page's world) and returns how many different pieces
    /// there are. Any earlier translation of the page is undone first, so the originals are always what's sent.
    @MainActor
    static func collect(in webView: WKWebView) async throws -> Int {
        try await call("return T.collect();", in: webView) as? Int ?? 0
    }

    /// The next batch to translate (`items`): text in view first, then text within `margin` points of the
    /// view. `left` is how many pieces haven't been sent yet anywhere on the page; `viewSent` how many of
    /// this batch are in view, and `view` how many in-view pieces still wait after it. Empty `items` with
    /// `left > 0` means what's near the view is done; the rest waits for scrolling (or to be shown).
    @MainActor
    static func pending(in webView: WKWebView, maxCount: Int, maxBytes: Int, margin: Double) async throws -> PendingText {
        let json = try await call("return T.pending(maxCount, maxBytes, margin);",
                                  arguments: ["maxCount": maxCount, "maxBytes": maxBytes, "margin": margin],
                                  in: webView) as? String ?? "{}"
        return try JSONDecoder().decode(PendingText.self, from: Data(json.utf8))
    }

    struct PendingText: Decodable, Sendable {
        var items: [PageTextSegment] = []
        var left = 0
        var viewSent = 0
        var view = 0
    }

    /// Writes translated text back. Returns how many nodes changed.
    @MainActor @discardableResult
    static func apply(_ translations: [String: String], in webView: WKWebView) async throws -> Int {
        let data = try JSONEncoder().encode(translations)
        let json = String(decoding: data, as: UTF8.self)
        return try await call("return T.apply(json);", arguments: ["json": json], in: webView) as? Int ?? 0
    }

    /// Puts the original text back. Returns how many nodes were restored.
    @MainActor @discardableResult
    static func restore(in webView: WKWebView) async throws -> Int {
        try await call("return T.restore();", in: webView) as? Int ?? 0
    }

    /// `<html lang>` and a short `innerText` sample, for language detection.
    @MainActor
    static func languageSample(in webView: WKWebView, maxLength: Int = 2_000) async throws -> PageLanguageSample {
        let json = try await call("return T.sample(max);", arguments: ["max": maxLength], in: webView) as? String ?? "{}"
        return try JSONDecoder().decode(PageLanguageSample.self, from: Data(json.utf8))
    }

    /// Every call carries the library; it's defined once per page (per world) and reused after that.
    /// Every function returns a value: the async WebKit API doesn't like `undefined` results.
    @MainActor
    private static func call(_ body: String, arguments: [String: Any] = [:], in webView: WKWebView) async throws -> Any? {
        try await webView.callAsyncJavaScript(library + "\n" + body, arguments: arguments, in: nil, contentWorld: world)
    }

    static let library = #"""
    const T = window.__wispTranslate || (window.__wispTranslate = (() => {
      const SKIP = new Set(['script', 'style', 'noscript', 'code', 'pre', 'textarea', 'input', 'select', 'svg', 'math', 'template']);
      const FIELDS = new Set(['input', 'textarea']);
      const ATTRS = ['placeholder', 'title', 'alt', 'aria-label'];
      const LETTER = /\p{L}/u;
      const MAX_ENTRIES = 20000;
      let entries = null;
      let groups = null;
      let lastQuietKey = null;

      const blocked = (el) => {
        if (el.getAttribute('translate') === 'no') return true;
        if (el.classList && el.classList.contains('notranslate')) return true;
        const editable = el.getAttribute('contenteditable');
        return editable !== null && editable !== 'false';
      };
      // Splits a value into leading whitespace, core text and trailing whitespace (null when there's nothing to translate).
      const entry = (value, extra) => {
        const start = value.length - value.trimStart().length;
        const core = value.trim();
        if (!core || !LETTER.test(core)) return null;
        const end = start + core.length;
        return Object.assign({ original: value, lead: value.slice(0, start), trail: value.slice(end), core }, extra);
      };
      const addAttributes = (el, list) => {
        for (const name of ATTRS) {
          const value = el.getAttribute(name);
          if (value === null) continue;
          const e = entry(value, { kind: 'a', el, name });
          if (e) list.push(e);
        }
      };
      const collect = () => {
        restore();
        const list = [];
        const root = document.body || document.documentElement;
        if (!root || blocked(document.documentElement) || blocked(root)) { entries = []; return '[]'; }
        if (document.title) {
          const e = entry(document.title, { kind: 'd' });
          if (e) list.push(e);
        }
        addAttributes(root, list);
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
          acceptNode(node) {
            if (node.nodeType === Node.TEXT_NODE) return NodeFilter.FILTER_ACCEPT;
            if (blocked(node)) return NodeFilter.FILTER_REJECT;
            const tag = node.localName;
            if (SKIP.has(tag)) {
              if (FIELDS.has(tag)) addAttributes(node, list);
              return NodeFilter.FILTER_REJECT;
            }
            addAttributes(node, list);
            return NodeFilter.FILTER_SKIP;
          }
        });
        for (let node = walker.nextNode(); node && list.length < MAX_ENTRIES; node = walker.nextNode()) {
          const e = entry(node.nodeValue, { kind: 't', node });
          if (e) list.push(e);
        }
        entries = list;
        // The same text appears many times on big pages (menus, "edit" links): it's translated once.
        const byCore = new Map();
        groups = [];
        for (const e of list) {
          let g = byCore.get(e.core);
          if (!g) { g = { core: e.core, members: [], sent: false }; byCore.set(e.core, g); groups.push(g); }
          g.members.push(e);
        }
        lastQuietKey = null;
        return groups.length;
      };

      // Where a piece of text is on screen: 0 in view, 1 within `margin` of it, -1 hidden or far away.
      const place = (e, margin) => {
        if (e.kind === 'd') return 0;
        const el = e.kind === 't' ? e.node.parentElement : e.el;
        if (!el || !el.isConnected) return -1;
        const r = el.getBoundingClientRect();
        if (r.width === 0 && r.height === 0) return -1;
        if (r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth) return 0;
        return r.bottom > -margin && r.top < innerHeight + margin ? 1 : -1;
      };
      // The next batch to translate: text in view first, then text within `margin` of it. Hidden and far
      // text waits until it's shown or scrolled near, so a long page costs only what's read.
      const pending = (maxCount, maxBytes, margin) => {
        if (!groups) return JSON.stringify({ items: [], left: 0, viewSent: 0, view: 0 });
        const key = [scrollX, scrollY, innerWidth, innerHeight, document.documentElement.scrollHeight].join(',');
        const left = groups.reduce((n, g) => n + (g.sent ? 0 : 1), 0);
        if (key === lastQuietKey) return JSON.stringify({ items: [], left, viewSent: 0, view: 0 });
        // Within each, the page's main content goes before menus and sidebars, so what you're reading changes first.
        const main = document.querySelector('main, [role="main"], article, #content');
        const inMain = (g) => !!main && g.members.some((e) => {
          const node = e.kind === 't' ? e.node : e.el;
          return !!node && main.contains(node);
        });
        const inView = [], inViewOther = [], nearby = [];
        groups.forEach((g, i) => {
          if (g.sent) return;
          let best = -1;
          for (const e of g.members) {
            const p = place(e, margin);
            if (p === 0) { best = 0; break; }
            if (p === 1) best = 1;
          }
          if (best === 0) (inMain(g) ? inView : inViewOther).push(i); else if (best === 1) nearby.push(i);
        });
        inView.push(...inViewOther);
        const items = [];
        let bytes = 0;
        for (const i of inView.concat(nearby)) {
          const size = new Blob([groups[i].core]).size;
          if (items.length && (items.length >= maxCount || bytes + size > maxBytes)) break;
          items.push({ id: String(i), text: groups[i].core });
          groups[i].sent = true;
          bytes += size;
        }
        const viewSent = Math.min(items.length, inView.length);
        lastQuietKey = items.length ? null : key;
        return JSON.stringify({ items, left: left - items.length, viewSent, view: inView.length - viewSent });
      };

      const read = (e) => e.kind === 't' ? e.node.nodeValue : e.kind === 'a' ? e.el.getAttribute(e.name) : document.title;
      const write = (e, value) => {
        if (e.kind === 't') e.node.nodeValue = value;
        else if (e.kind === 'a') e.el.setAttribute(e.name, value);
        else document.title = value;
      };

      const apply = (json) => {
        if (!entries) return 0;
        const items = JSON.parse(json);
        let count = 0;
        for (const id in items) {
          const g = groups && groups[Number(id)];
          if (!g) continue;
          for (const e of g.members) {
            // Skip text the page changed since it was collected.
            if (read(e) !== (e.applied === undefined ? e.original : e.applied)) continue;
            const value = e.lead + items[id] + e.trail;
            if (value !== read(e)) write(e, value);
            e.applied = value;
            count++;
          }
        }
        return count;
      };

      const restore = () => {
        if (!entries) return 0;
        let count = 0;
        for (const e of entries) {
          // Leave text alone if the page replaced it after we translated it.
          if (e.applied === undefined || read(e) !== e.applied) continue;
          if (e.applied !== e.original) write(e, e.original);
          count++;
        }
        entries = null;
        groups = null;
        return count;
      };

      const sample = (max) => {
        const lang = (document.documentElement.getAttribute('lang') || '').trim();
        // Walk text nodes and stop at `max` characters: `innerText` would lay out and copy the whole page.
        let text = '';
        if (document.body) {
          const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
            acceptNode: (node) => {
              const parent = node.parentElement;
              return parent && SKIP.has(parent.tagName.toLowerCase()) ? NodeFilter.FILTER_REJECT : NodeFilter.FILTER_ACCEPT;
            }
          });
          while (text.length < max && walker.nextNode()) {
            const piece = walker.currentNode.nodeValue.trim();
            if (piece) text += piece + ' ';
          }
          text = text.slice(0, max);
        }
        return JSON.stringify({ lang, text });
      };

      return { collect, pending, apply, restore, sample };
    })());
    """#
}

/// What language detection reads from a page.
struct PageLanguageSample: Codable, Sendable, Equatable {
    var lang: String
    var text: String
}
