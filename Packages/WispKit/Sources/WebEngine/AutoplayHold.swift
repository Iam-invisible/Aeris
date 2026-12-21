import WebKit

/// Battery saver's "videos wait for a click": while it's on, pages can't start audio or video until you've
/// clicked or typed on them. New web views get WebKit's own rule; pages loaded after it turns on also get a small
/// script, because WebKit's rule is fixed when a web view is made.
@MainActor
public enum AutoplayHold {
    static let scriptName = "wisp.autoplayHold"
    /// Read by `WebProfile.makeConfiguration`.
    public private(set) static var isOn = false

    public static func apply(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        WebProfile.setFeatureScript(on ? userScript() : nil, named: scriptName)
    }

    static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)
    }

    static let source = """
    (() => {
      if (window.__wispAutoplayHold) return;
      window.__wispAutoplayHold = true;
      const play = HTMLMediaElement.prototype.play;
      HTMLMediaElement.prototype.play = function () {
        const activation = navigator.userActivation;
        if (activation && !activation.hasBeenActive) {
          return Promise.reject(new DOMException("Waiting for a click (battery saver)", "NotAllowedError"));
        }
        return play.apply(this, arguments);
      };
    })();
    """
}
