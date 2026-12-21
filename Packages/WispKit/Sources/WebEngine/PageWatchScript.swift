import BrowserCore
import WebKit

/// Page watch on the page: picking the part to watch, and reading its text later. Runs in a content world of
/// its own, so the page can't see or trigger it.
@MainActor
public enum PageWatchScript {
    static let world = WKContentWorld.world(name: "WispPageWatch")

    /// What was picked: a selector for the element and its text now.
    public struct Pick: Sendable, Equatable {
        public var selector: String
        public var text: String
    }

    /// Outlines the element under the pointer; a click picks it. Nil after Escape, `stop`, or if the page goes.
    public static func pick(in webView: WKWebView) async -> Pick? {
        guard let result = try? await webView.callAsyncJavaScript(pickSource, arguments: [:], in: nil,
                                                                   contentWorld: world) as? [String: Any],
              let selector = result["selector"] as? String, let text = result["text"] as? String else { return nil }
        return Pick(selector: selector, text: text)
    }

    public static func stop(in webView: WKWebView) async {
        _ = try? await webView.evaluateJavaScript("globalThis.__wispWatchStop && globalThis.__wispWatchStop(); true",
                                                  in: nil, contentWorld: world)
    }

    /// The element's text, or nil when it isn't on the page (yet).
    public static func read(_ selector: String, in webView: WKWebView, matching url: URL? = nil) async -> String? {
        guard url == nil || webView.url == url else { return nil }
        let result = try? await webView.callAsyncJavaScript("""
            try {
              const el = document.querySelector(selector);
              if (!el || el.isContentEditable || el.closest("input,textarea,select")) return null;
              const text = (el.innerText || el.textContent || "").trim();
              return text.length ? text.slice(0, 400) : null;
            } catch (e) { return null; }
            """, arguments: ["selector": selector], in: nil, contentWorld: world)
        guard url == nil || webView.url == url else { return nil }
        return result as? String
    }

    static let pickSource = """
    if (globalThis.__wispWatchStop) globalThis.__wispWatchStop();
    return await new Promise((resolve) => {
      const box = document.createElement("div");
      box.style.cssText = "position:fixed;z-index:2147483647;pointer-events:none;border:1.5px solid #111;" +
        "box-shadow:0 0 0 1.5px rgba(255,255,255,.9),0 4px 18px rgba(0,0,0,.18);background:rgba(17,17,17,.06);" +
        "border-radius:5px;transition:all 70ms ease-out;display:none";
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
      const textOf = (el) => (el.innerText || el.textContent || "").trim();
      const move = (e) => {
        let el = e.target;
        if (!(el instanceof Element) || el === document.documentElement || el === document.body || !textOf(el)) {
          box.style.display = "none"; current = null; return;
        }
        current = el;
        const r = el.getBoundingClientRect();
        Object.assign(box.style, { display: "block", left: (r.left - 3) + "px", top: (r.top - 3) + "px",
                                   width: (r.width + 6) + "px", height: (r.height + 6) + "px" });
      };
      const swallow = (e) => { e.preventDefault(); e.stopPropagation(); e.stopImmediatePropagation(); };
      const click = (e) => {
        swallow(e);
        const el = current;
        if (!el || el.isContentEditable || el.closest("input,textarea,select")) return;
        finish({ selector: selectorFor(el), text: textOf(el).slice(0, 400) });
      };
      const key = (e) => { if (e.key === "Escape") { swallow(e); finish(null); } };
      const finish = (value) => {
        document.removeEventListener("mousemove", move, true);
        document.removeEventListener("click", click, true);
        document.removeEventListener("mousedown", swallow, true);
        document.removeEventListener("mouseup", swallow, true);
        document.removeEventListener("keydown", key, true);
        box.remove();
        delete globalThis.__wispWatchStop;
        resolve(value);
      };
      globalThis.__wispWatchStop = () => finish(null);
      document.addEventListener("mousemove", move, true);
      document.addEventListener("click", click, true);
      document.addEventListener("mousedown", swallow, true);
      document.addEventListener("mouseup", swallow, true);
      document.addEventListener("keydown", key, true);
    });
    """
}

/// Checks a watched page in a hidden web view that's thrown away right after, so watching costs no open tab.
/// Uses the regular profile (sign-ins and Shields apply), one page at a time.
@MainActor
public final class PageWatchChecker: NSObject, WKNavigationDelegate {
    private var finished: CheckedContinuation<Bool, Never>?

    /// The watched element's text on the page now, or nil if the page didn't load or the element isn't there.
    public static func read(_ url: URL, selector: String, profile: WebProfile = .standard,
                            timeout: Duration = .seconds(30), requireSameURL: Bool = false) async -> String? {
        let checker = PageWatchChecker()
        return await checker.run(url, selector: selector, profile: profile, timeout: timeout, requireSameURL: requireSameURL)
    }

    private func run(_ url: URL, selector: String, profile: WebProfile, timeout: Duration, requireSameURL: Bool) async -> String? {
        let webView = profile.makeWebView()
        webView.frame = CGRect(x: 0, y: 0, width: 1280, height: 900)
        webView.navigationDelegate = self
        defer {
            webView.stopLoading()
            webView.navigationDelegate = nil
        }
        let timer = Task { [weak self] in
            try? await Task.sleep(for: timeout)
            self?.complete(false)
        }
        let loaded = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                finished = continuation
                webView.load(URLRequest(url: url))
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.complete(false) }
        }
        timer.cancel()
        guard loaded else { return nil }
        // Many shops fill in prices after the page loads, so look a few times.
        for attempt in 0..<6 {
            guard !Task.isCancelled else { return nil }
            if let text = await PageWatchScript.read(selector, in: webView, matching: requireSameURL ? url : nil) { return text }
            if attempt < 5 { try? await Task.sleep(for: .seconds(1.5)) }
        }
        return nil
    }

    private func complete(_ ok: Bool) {
        finished?.resume(returning: ok)
        finished = nil
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { complete(true) }
    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        complete(false)
    }
    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                        withError error: any Error) {
        complete(false)
    }
}
