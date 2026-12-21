import AppKit
import WebKit

/// What a page asked Wisp to show: its right-click menu, or the list of a drop-down (`<select>`).
public enum PageMenuRequest: Sendable {
    /// A right-click on the page. Each part is set when the click was on one: a link, an image, selected text.
    case context(link: URL?, linkText: String?, image: URL?, selection: String?)
    /// A drop-down's choices. `rect` is the control in the web view's points, from the top left, when it's in the
    /// main frame (an iframe's offset isn't known, so the menu opens at the pointer).
    case select(options: [Option], selected: Int, rect: CGRect?)

    public struct Option: Sendable {
        public let label: String
        public let group: String?
        public let isEnabled: Bool
    }
}

/// Sends a page's right-click and its drop-downs to Wisp, so they open as Wisp menus instead of macOS's.
///
/// Why: macOS's menus looked bolted on next to Wisp's cards. A small script in Wisp's own content world (the
/// page can't see or fake it) cancels the page's default menu and tells Wisp what was clicked; Wisp builds the
/// menu. Text fields keep macOS's menu (spelling, Writing Tools, autofill), so do videos (their controls) and any
/// page that shows its own menu. Holding ⌥ while right-clicking gives macOS's menu everywhere.
/// A drop-down waits for the answer (the chosen index) and sets it, firing `input` and `change` like a real pick.
public final class PageMenuScript: NSObject, WKScriptMessageHandlerWithReply {
    public static let scriptName = "wisp.pageMenu"
    public static let handlerName = "wispPageMenu"
    public static let world = WKContentWorld.world(name: "wisp.pageMenu")

    /// Shows the menu for a web view, calling `reply` with the chosen drop-down index (or nil) when it closes.
    /// Set by the app.
    @MainActor public static var present: (@MainActor (PageMenuRequest, WKWebView, @escaping @MainActor (Int?) -> Void) -> Void)?

    public static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: world)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        let isMainFrame = message.frameInfo.isMainFrame
        guard let body = message.body as? [String: Any], let request = Self.request(from: body, isMainFrame: isMainFrame) else {
            replyHandler(nil, nil)
            return
        }
        MainActor.assumeIsolated {
            guard let webView = message.webView, let present = Self.present else {
                replyHandler(nil, nil)
                return
            }
            if case .context = request { replyHandler(nil, nil) }
            present(request, webView) { index in
                if case .select = request { replyHandler(index, nil) }
            }
        }
    }

    static func request(from body: [String: Any], isMainFrame: Bool) -> PageMenuRequest? {
        switch body["kind"] as? String {
        case "context":
            func url(_ key: String) -> URL? {
                (body[key] as? String).flatMap(URL.init(string:)).flatMap { ["http", "https", "data", "file"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
            }
            let text = (body["selection"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let linkText = (body["linkText"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            return .context(link: url("link"), linkText: linkText, image: url("image"), selection: text)
        case "select":
            guard let raw = body["options"] as? [[String: Any]] else { return nil }
            let options = raw.map { option in
                PageMenuRequest.Option(label: option["label"] as? String ?? "",
                                       group: option["group"] as? String,
                                       isEnabled: !(option["disabled"] as? Bool ?? false))
            }
            var rect: CGRect?
            if isMainFrame, let values = body["rect"] as? [Double], values.count == 4 {
                rect = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            }
            return .select(options: options, selected: body["selected"] as? Int ?? -1, rect: rect)
        default:
            return nil
        }
    }

    static let source = #"""
    (() => {
      if (window.__wispPageMenu) return;
      Object.defineProperty(window, "__wispPageMenu", { value: true });
      const post = data => window.webkit.messageHandlers.wispPageMenu.postMessage(data);
      const editable = el => el.isContentEditable || !!el.closest("input, textarea, [contenteditable]:not([contenteditable=false])");
      const inSelection = (sel, x, y) => {
        for (let i = 0; i < sel.rangeCount; i++) {
          for (const r of sel.getRangeAt(i).getClientRects()) {
            if (x >= r.left - 2 && x <= r.right + 2 && y >= r.top - 2 && y <= r.bottom + 2) return true;
          }
        }
        return false;
      };

      addEventListener("contextmenu", e => {
        if (!e.isTrusted || e.defaultPrevented || e.altKey) return;
        const t = e.target instanceof Element ? e.target : e.target && e.target.parentElement;
        if (!t || editable(t) || t.closest("video, audio, embed, object")) return;
        const link = t.closest("a[href]");
        const img = t.closest("img");
        const sel = getSelection();
        const text = sel && !sel.isCollapsed && inSelection(sel, e.clientX, e.clientY) ? String(sel).trim() : "";
        e.preventDefault();
        try {
          post({ kind: "context", link: link ? link.href : null,
                 linkText: link ? (link.innerText || "").trim().slice(0, 300) : null,
                 image: img ? (img.currentSrc || img.src) : null, selection: text.slice(0, 5000) });
        } catch (error) {}
      }, false);

      const popup = s => s instanceof HTMLSelectElement && !s.multiple && s.size <= 1 && !s.disabled;
      let open = false;
      const show = async s => {
        if (open) return;
        open = true;
        const options = [...s.options].map(o => {
          const g = o.parentElement instanceof HTMLOptGroupElement ? o.parentElement : null;
          return { label: o.label || o.text, group: g ? g.label : null, disabled: o.disabled || !!(g && g.disabled) };
        });
        const r = s.getBoundingClientRect();
        let index = null;
        try {
          index = await post({ kind: "select", options, selected: s.selectedIndex, rect: [r.left, r.top, r.width, r.height] });
        } catch (error) {}
        open = false;
        s.focus();
        if (typeof index === "number" && index >= 0 && index < s.options.length && index !== s.selectedIndex) {
          s.selectedIndex = index;
          s.dispatchEvent(new Event("input", { bubbles: true }));
          s.dispatchEvent(new Event("change", { bubbles: true }));
        }
      };
      addEventListener("mousedown", e => {
        if (!e.isTrusted || e.button !== 0 || e.defaultPrevented || e.ctrlKey || e.altKey) return;
        const s = e.target instanceof Element ? e.target.closest("select") : null;
        if (!popup(s)) return;
        e.preventDefault();
        s.focus();
        show(s);
      }, true);
      addEventListener("keydown", e => {
        const s = e.target;
        if (!e.isTrusted || e.defaultPrevented || !popup(s) || e.metaKey || e.ctrlKey || e.altKey) return;
        if (e.key === " " || e.key === "ArrowDown" || e.key === "ArrowUp") {
          e.preventDefault();
          show(s);
        }
      }, true);
    })();
    """#
}
