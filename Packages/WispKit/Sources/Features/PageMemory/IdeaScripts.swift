import BrowserCore
import Foundation
import WebKit

/// What a page tells Wisp about the ideas marked on it.
public enum IdeaMessage: Sendable, Equatable {
    /// The pointer rested on a marked idea. `rect` is in the web view's points, top-left origin.
    case hovered(key: String, rect: CGRect)
    /// The pointer left it, or the page scrolled.
    case left
}

/// Finds ideas you've met on a page, underlines the first mention of each, and lists the page's own key terms.
///
/// Why an overlay in a closed shadow root instead of wrapping the words (as highlights do): what you know is private, and
/// a page could read marks put in its own text, or test you by listing words and seeing which get marked. The page sees
/// only that the layer exists, and it's there whether or not anything matched. Nothing is installed at load: Wisp runs
/// this on demand in its own content world, only when you have ideas to look for.
public final class IdeaScripts: NSObject, WKScriptMessageHandlerWithReply {
    public static let world = WKContentWorld.world(name: "wisp.ideas")
    public static let handlerName = "wispIdeas"

    private let received: @MainActor (WKWebView, IdeaMessage) -> Void

    public init(received: @escaping @MainActor (WKWebView, IdeaMessage) -> Void) {
        self.received = received
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        guard message.frameInfo.isMainFrame, let body = message.body as? [String: Any] else { return }
        MainActor.assumeIsolated {
            guard let webView = message.webView else { return }
            if let parsed = Self.parse(body, width: webView.bounds.width) { received(webView, parsed) }
        }
    }

    static func parse(_ body: [String: Any], width: CGFloat) -> IdeaMessage? {
        func number(_ key: String) -> CGFloat { CGFloat((body[key] as? NSNumber)?.doubleValue ?? 0) }
        switch body["kind"] as? String {
        case "left": return .left
        case "hovered":
            guard let key = body["key"] as? String, !key.isEmpty else { return nil }
            // CSS pixels to points: page zoom shows in the viewport's width.
            let viewport = number("viewport")
            let scale = viewport > 0 && width > 0 ? width / viewport : 1
            return .hovered(key: key, rect: CGRect(x: number("x") * scale, y: number("y") * scale,
                                                   width: number("width") * scale, height: number("height") * scale))
        default: return nil
        }
    }

    /// Marks the ideas in `keys` (`IdeaTerm.key`s) and returns what the page has, or nil when there's too little text.
    @MainActor
    public static func scan(_ webView: WKWebView, for keys: [String]) async -> PageIdeas? {
        let value = try? await webView.callAsyncJavaScript(source + "\nreturn window.__wispIdeas.scan(keys);",
                                                           arguments: ["keys": keys], contentWorld: world)
        guard let result = value as? [String: Any], let known = result["known"] as? [String] else { return nil }
        let candidates = (result["candidates"] as? [[String: Any]] ?? []).compactMap { item -> IdeaCandidate? in
            guard let text = item["text"] as? String, let key = item["key"] as? String,
                  let count = item["count"] as? Int else { return nil }
            return IdeaCandidate(text: text, key: key, count: count, isMarked: item["marked"] as? Bool ?? false)
        }
        return PageIdeas(known: known, candidates: candidates)
    }

    /// Scrolls to a new idea's first mention and lights it up for a moment.
    @MainActor
    @discardableResult
    public static func show(_ key: String, in webView: WKWebView) async -> Bool {
        let value = try? await webView.callAsyncJavaScript(
            "return window.__wispIdeas ? window.__wispIdeas.show(key) : false", arguments: ["key": key], contentWorld: world)
        return value as? Bool ?? false
    }

    /// Takes the marks off (the switch was turned off).
    @MainActor
    public static func clear(_ webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript("if (window.__wispIdeas) window.__wispIdeas.clear(); return true",
                                                   contentWorld: world)
    }
}

extension IdeaScripts {
    /// `fold` and `stem` follow `IdeaTerm.words`.
    static let source = #"""
    if (!window.__wispIdeas) (() => {
      const post = m => { try { window.webkit.messageHandlers.wispIdeas.postMessage(m); } catch (e) {} };
      const MAX_WORDS = 5, MAX_TOKENS = 60000, MIN_TEXT = 400;
      const SKIP = "script,style,noscript,textarea,select,option,button,input,nav,aside,footer,pre,code,svg,math,"
        + "[contenteditable=''],[contenteditable=true],[role=navigation],[aria-hidden=true],[hidden]";
      const BLOCK = "p,li,td,th,dd,dt,h1,h2,h3,h4,h5,h6,blockquote,figcaption,caption,div,section,article,main,body";
      const fold = w => w.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
      const stem = w => {
        if (w.length <= 3 || !w.endsWith("s")) return w;
        if (w.length > 4 && w.endsWith("ies")) return w.slice(0, -3) + "y";
        return /(ss|us|is)$/.test(w) ? w : w.slice(0, -1);
      };
      const keyOf = text => {
        const words = (text.match(/[\p{L}\p{N}\p{M}]+/gu) || []).map(fold);
        while (words.length > 1 && ["a", "an", "the"].includes(words[0])) words.shift();
        return words.map(stem).join(" ");
      };

      let layer = null, shadow = null, marks = [], fresh = new Map(), root = null;
      let hovered = null, pending = null, enterTimer = 0, leaveTimer = 0, drawQueued = false, moveQueued = false, lastMove = null;

      const makeLayer = () => {
        if (layer && layer.isConnected) return;
        layer = document.createElement("wisp-layer");
        const set = (k, v) => layer.style.setProperty(k, v, "important");
        for (const [k, v] of [["all", "initial"], ["position", "absolute"], ["left", "0"], ["top", "0"], ["width", "0"],
                              ["height", "0"], ["pointer-events", "none"], ["display", "block"]]) set(k, v);
        shadow = layer.attachShadow({ mode: "closed" });
        document.documentElement.appendChild(layer);
      };

      // Every word of the readable text, with where it is and which block it belongs to.
      const readWords = () => {
        const skipped = new Map(), blocks = new Map(), tokens = [];
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        let previous = null;
        while (walker.nextNode() && tokens.length < MAX_TOKENS) {
          const node = walker.currentNode, parent = node.parentElement, text = node.nodeValue;
          if (!parent) continue;
          if (!skipped.has(parent)) skipped.set(parent, !!parent.closest(SKIP));
          if (skipped.get(parent)) continue;
          if (!blocks.has(parent)) blocks.set(parent, parent.closest(BLOCK));
          const block = blocks.get(parent);
          let last = 0;
          for (const match of text.matchAll(/[\p{L}\p{N}\p{M}]+/gu)) {
            // A phrase doesn't run across a sentence end or into another block.
            const gap = text.slice(last, match.index);
            const joined = previous && previous.block === block && !/[.!?;:•|]/.test((previous.tail || "") + gap);
            last = match.index + match[0].length;
            if (previous) previous.tail = "";
            const token = { word: stem(fold(match[0])), node, start: match.index, end: last, block, joined, tail: "" };
            tokens.push(token);
            previous = token;
          }
          if (previous && previous.block === block) previous.tail += text.slice(last);
        }
        return tokens;
      };

      // Calls `hit(key, from, to)` for every phrase in `keys` found in the words, longest first at each place.
      const findAll = (tokens, keys, hit) => {
        const byFirst = new Map();
        for (const key of keys) {
          const words = key.split(" ");
          if (!byFirst.has(words[0])) byFirst.set(words[0], []);
          byFirst.get(words[0]).push({ key, words });
        }
        for (const list of byFirst.values()) list.sort((a, b) => b.words.length - a.words.length);
        for (let i = 0; i < tokens.length; i++) {
          const list = byFirst.get(tokens[i].word);
          if (!list) continue;
          for (const { key, words } of list) {
            let n = 1;
            while (n < words.length && i + n < tokens.length && tokens[i + n].joined && tokens[i + n].word === words[n]) n++;
            if (n === words.length) { hit(key, tokens[i], tokens[i + n - 1]); i += n - 1; break; }
          }
        }
      };

      const rangeOf = (from, to) => {
        const range = document.createRange();
        range.setStart(from.node, from.start);
        range.setEnd(to.node, to.end);
        return range;
      };
      const boxes = range => [...range.getClientRects()].filter(r => r.width > 1 && r.height > 1);
      const isHeading = token => !!(token.block && /^H[1-6]$/.test(token.block.tagName));

      const draw = () => {
        drawQueued = false;
        if (!shadow) return;
        const origin = layer.getBoundingClientRect();
        const lines = document.createDocumentFragment();
        for (const mark of marks) {
          mark.rects = [];
          if (!mark.range.startContainer.isConnected) continue;
          const seen = new Set();
          for (const r of boxes(mark.range)) {
            const id = Math.round(r.left) + "," + Math.round(r.bottom);
            if (seen.has(id)) continue;
            seen.add(id);
            mark.rects.push({ left: r.left + scrollX, top: r.top + scrollY, right: r.right + scrollX, bottom: r.bottom + scrollY });
            const line = document.createElement("div");
            line.style.cssText = "position:absolute;box-sizing:border-box;height:0;border-bottom:1.5px dotted " + mark.color
              + ";opacity:.8;left:" + (r.left - origin.left) + "px;top:" + (r.bottom - origin.top) + "px;width:" + r.width + "px";
            lines.appendChild(line);
          }
        }
        for (const old of [...shadow.querySelectorAll("div:not(.glow)")]) old.remove();
        shadow.appendChild(lines);
      };
      const queueDraw = () => { if (!drawQueued) { drawQueued = true; requestAnimationFrame(draw); } };

      const markAt = (x, y) => marks.find(m => m.rects.some(r => x >= r.left - 2 && x <= r.right + 2 && y >= r.top - 2 && y <= r.bottom + 4));
      const leave = () => {
        clearTimeout(enterTimer); pending = null;
        if (!hovered || leaveTimer) return;
        leaveTimer = setTimeout(() => { leaveTimer = 0; hovered = null; post({ kind: "left" }); }, 250);
      };
      const hover = () => {
        moveQueued = false;
        const mark = lastMove.buttons ? null : markAt(lastMove.x, lastMove.y);
        if (!mark) return leave();
        if (mark === hovered) { clearTimeout(leaveTimer); leaveTimer = 0; return; }
        if (mark === pending) return;
        clearTimeout(enterTimer);
        pending = mark;
        enterTimer = setTimeout(() => {
          pending = null;
          clearTimeout(leaveTimer); leaveTimer = 0;
          const rect = boxes(mark.range).find(r => r.bottom > 0 && r.top < innerHeight);
          if (!rect) return;
          hovered = mark;
          post({ kind: "hovered", key: mark.key, x: rect.left, y: rect.top, width: rect.width, height: rect.height, viewport: innerWidth });
        }, 300);
      };
      const onMove = e => {
        if (!e.isTrusted || !marks.length) return;
        lastMove = { x: e.pageX, y: e.pageY, buttons: e.buttons };
        if (!moveQueued) { moveQueued = true; setTimeout(hover, 30); }
      };
      const onOut = e => { if (!e.relatedTarget) leave(); };
      const onScroll = e => {
        clearTimeout(enterTimer); pending = null;
        if (hovered) { clearTimeout(leaveTimer); leaveTimer = 0; hovered = null; post({ kind: "left" }); }
        // The layer scrolls with the page, but not with a box that scrolls inside it.
        if (e.target !== document) queueDraw();
      };
      const resized = new ResizeObserver(queueDraw);
      let listening = false;
      const listen = on => {
        if (on === listening) return;
        listening = on;
        const change = on ? addEventListener : removeEventListener;
        change("mousemove", onMove, { capture: true, passive: true });
        change("mouseout", onOut, { capture: true, passive: true });
        change("scroll", onScroll, { capture: true, passive: true });
        if (on) { resized.observe(document.documentElement); if (document.body) resized.observe(document.body); }
        else resized.disconnect();
      };

      const scan = keys => {
        const main = [...document.querySelectorAll("article, main, [role=main]")]
          .sort((a, b) => b.textContent.length - a.textContent.length)[0];
        root = main && main.textContent.length > MIN_TEXT ? main : document.body;
        marks = []; fresh = new Map();
        // Made before looking at anything, so whether it's there says nothing about what matched.
        makeLayer();
        const tokens = root ? readWords() : [];
        if (tokens.length < 60) { queueDraw(); return null; }

        const known = new Map();
        findAll(tokens, keys, (key, from, to) => {
          const found = known.get(key);
          if (found && found.range) return;
          // The first mention you can see in the text; a heading only counts as met.
          const range = isHeading(from) ? null : rangeOf(from, to);
          known.set(key, { range: range && boxes(range).length ? range : null, parent: from.node.parentElement });
        });
        for (const [key, { range, parent }] of known) {
          if (range) marks.push({ key, range, rects: [], color: getComputedStyle(parent).color });
        }

        const candidates = new Map();
        for (const element of root.querySelectorAll("dfn, p b, p strong, p a, li b, li strong, li a, dd a")) {
          if (candidates.size >= 400) break;
          if (element.closest(SKIP) || element.closest("sup, cite, [role=note]")) continue;
          const text = element.textContent.replace(/\s+/g, " ").trim();
          if (text.length < 3 || text.length > 60) continue;
          const key = keyOf(text), marked = element.tagName !== "A";
          if (!key || key.split(" ").length > MAX_WORDS) continue;
          const old = candidates.get(key);
          if (old) old.marked = old.marked || marked;
          else candidates.set(key, { text, key, marked, count: 0 });
        }
        findAll(tokens, candidates.keys(), (key, from, to) => {
          candidates.get(key).count += 1;
          if (!fresh.has(key)) fresh.set(key, { from, to });
        });
        listen(marks.length > 0);
        draw();
        return { known: [...known.keys()], candidates: [...candidates.values()].filter(c => c.count > 0) };
      };

      const show = key => {
        const place = fresh.get(key);
        if (!place || !place.from.node.isConnected || !shadow) return false;
        const range = rangeOf(place.from, place.to), rect = boxes(range)[0];
        if (!rect) return false;
        const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
        const element = place.from.node.parentElement;
        element.scrollIntoView({ block: "center", behavior: calm ? "auto" : "smooth" });
        for (const old of shadow.querySelectorAll(".glow")) old.remove();
        const origin = layer.getBoundingClientRect(), color = getComputedStyle(element).color;
        for (const r of boxes(range)) {
          const glow = document.createElement("div");
          glow.className = "glow";
          glow.style.cssText = "position:absolute;border-radius:4px;background:" + color + ";opacity:.16;left:"
            + (r.left - origin.left - 3) + "px;top:" + (r.top - origin.top - 1) + "px;width:" + (r.width + 6) + "px;height:"
            + (r.height + 2) + "px" + (calm ? "" : ";transition:opacity .6s");
          shadow.appendChild(glow);
          setTimeout(() => { glow.style.opacity = "0"; }, 2600);
          setTimeout(() => glow.remove(), 3300);
        }
        return true;
      };

      const clear = () => {
        listen(false);
        marks = []; fresh = new Map(); hovered = null;
        if (layer) layer.remove();
        layer = shadow = null;
      };
      // Tests look through this; pages can't reach Wisp's content world.
      const inspect = () => ({ lines: shadow ? shadow.querySelectorAll("div:not(.glow)").length : 0,
                               marked: marks.map(m => m.range.toString()) });
      Object.defineProperty(window, "__wispIdeas", { value: { scan, show, clear, inspect, keyOf } });
    })();
    """#
}
