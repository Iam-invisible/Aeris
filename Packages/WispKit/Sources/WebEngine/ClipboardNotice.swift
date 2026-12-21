import WebKit

/// Reports page API calls without inspecting their arguments, results or pasteboard contents.
/// Page scripts can bypass wrappers, so this is a notice, never an authorization decision.
@MainActor
public final class ClipboardNotice: NSObject, WKScriptMessageHandlerWithReply {
    private static let name = "wispClipboardNotice"
    private let report: (WKWebView, String, String) -> Void

    private init(report: @escaping (WKWebView, String, String) -> Void) { self.report = report }

    public static func configure(enabled: Bool, report: @escaping (WKWebView, String, String) -> Void) {
        WebProfile.setFeatureMessageHandler(enabled ? ClipboardNotice(report: report) : nil, named: name, in: .page)
        WebProfile.setFeatureScript(enabled ? WKUserScript(source: source, injectionTime: .atDocumentStart,
                                                           forMainFrameOnly: false, in: .page) : nil, named: name)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        guard let web = message.webView, let action = message.body as? String,
              action == "read" || action == "write" else { return }
        let host = message.frameInfo.securityOrigin.host
        report(web, host.isEmpty ? "This page" : host, action)
    }

    static let source = """
    (() => {
      const proto = globalThis.Clipboard?.prototype;
      if (!proto) return;
      const apply = Reflect.apply, sent = Object.create(null);
      for (const method of ['read', 'readText', 'write', 'writeText']) {
        const original = proto[method], action = method.startsWith('read') ? 'read' : 'write';
        if (typeof original !== 'function') continue;
        try {
          proto[method] = function(...args) {
            try {
              const now = performance.now();
              if (sent[action] === undefined || now - sent[action] >= 1500) {
                sent[action] = now;
                window.webkit.messageHandlers.wispClipboardNotice.postMessage(action).catch(() => {});
              }
            } catch {}
            return apply(original, this, args);
          };
        } catch {}
      }
    })();
    """
}
