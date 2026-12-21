import Foundation
import WebKit

/// Each tab's own volume. WebKit has no public per-page volume (only mute, through `TabAudio`), so a small
/// page script scales what the page plays: every `<audio>` and `<video>`, and Web Audio through one gain
/// node per audio context, in every frame (the main frame passes the level down to its frames).
///
/// Why this way: it's public web API, so it can't break with a WebKit update the way an SPI could, and it
/// covers Web Audio, which WebKit's testing-only `_setMediaVolumeForTesting:` doesn't.
/// How the page keeps working: the page still reads and sets `volume` as usual and sees its own value;
/// the script plays it at that value × the tab's level. The script does nothing at all (no patching) until
/// a tab's level is first set below 100%, so pages you never turn down are untouched.
/// Known gap: Web Audio connected before the first change on that page plays at full level until reload.
@MainActor
public enum TabVolume {
    public static let scriptName = "wisp.tabVolume"

    /// Goes in every frame of every page, at document start, in the page's own world (it has to wrap the
    /// page's own `HTMLMediaElement` and `AudioNode`).
    public static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)
    }

    /// Sets a page's level (0…1). Safe on any page; one without the script ignores it.
    public static func apply(_ level: Double, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript(
            "if (typeof window.__wispTabVolume === 'function') window.__wispTabVolume(level);",
            arguments: ["level": min(max(level, 0), 1)], in: nil, contentWorld: .page)
    }

    static let source = #"""
    (() => {
      if (Object.getOwnPropertyDescriptor(window, "__wispTabVolume")) return;
      let level = 1, active = false, realVolume = null;
      const media = new Set(), wanted = new WeakMap(), gains = new Set(), masters = new WeakMap();

      const forward = target => { try { target.postMessage({ wispTabVolume: level }, "*"); } catch (e) {} };
      const forwardAll = () => { for (let i = 0; i < window.frames.length; i++) forward(window.frames[i]); };

      // Plays an element at the volume the page asked for, times the tab's level.
      const track = el => {
        if (!realVolume) return;
        if (!wanted.has(el)) { wanted.set(el, realVolume.get.call(el)); media.add(new WeakRef(el)); }
        const value = wanted.get(el) * level;
        if (realVolume.get.call(el) !== value) realVolume.set.call(el, value);
      };

      const activate = () => {
        active = true;
        const proto = HTMLMediaElement.prototype;
        const descriptor = Object.getOwnPropertyDescriptor(proto, "volume");
        if (descriptor && descriptor.get && descriptor.set) {
          realVolume = descriptor;
          Object.defineProperty(proto, "volume", {
            configurable: true, enumerable: descriptor.enumerable,
            get() { return wanted.has(this) ? wanted.get(this) : descriptor.get.call(this); },
            set(value) {
              const number = Number(value);
              if (!(number >= 0 && number <= 1)) { descriptor.set.call(this, value); return; }
              if (!wanted.has(this)) media.add(new WeakRef(this));
              wanted.set(this, number);
              descriptor.set.call(this, number * level);
            }
          });
          const play = proto.play;
          proto.play = function () { track(this); return play.apply(this, arguments); };
          document.addEventListener("play", e => { if (e.target instanceof HTMLMediaElement) track(e.target); }, true);
          for (const el of document.querySelectorAll("audio, video")) track(el);
        }
        if (window.AudioNode && window.AudioDestinationNode) {
          const connect = AudioNode.prototype.connect, disconnect = AudioNode.prototype.disconnect;
          const master = destination => {
            const context = destination.context;
            if (window.OfflineAudioContext && context instanceof OfflineAudioContext) return null;
            let gain = masters.get(context);
            if (!gain) {
              gain = context.createGain();
              gain.gain.value = level;
              connect.call(gain, destination);
              masters.set(context, gain);
              gains.add(new WeakRef(gain));
            }
            return gain;
          };
          AudioNode.prototype.connect = function (target, ...rest) {
            const gain = target instanceof AudioDestinationNode ? master(target) : null;
            if (!gain) return connect.call(this, target, ...rest);
            connect.call(this, gain, ...rest);
            return target;
          };
          AudioNode.prototype.disconnect = function (target, ...rest) {
            const gain = target instanceof AudioDestinationNode ? masters.get(target.context) : null;
            return gain ? disconnect.call(this, gain, ...rest) : disconnect.apply(this, arguments);
          };
        }
        // Frames that load later get the level too.
        document.addEventListener("load", e => {
          if (e.target instanceof HTMLIFrameElement && e.target.contentWindow) forward(e.target.contentWindow);
        }, true);
      };

      const setLevel = value => {
        const next = Math.min(1, Math.max(0, Number(value)));
        if (!(next >= 0)) return;
        if (!active) {
          if (next === 1) return;
          activate();
        }
        level = next;
        for (const ref of media) { const el = ref.deref(); if (el) track(el); else media.delete(ref); }
        for (const ref of gains) { const gain = ref.deref(); if (gain) gain.gain.value = level; else gains.delete(ref); }
        forwardAll();
      };

      Object.defineProperty(window, "__wispTabVolume", { value: setLevel });
      // A frame takes its level from its parent only, and the page's own listeners don't see the message.
      if (window.parent !== window) {
        window.addEventListener("message", e => {
          const data = e.data;
          if (e.source !== window.parent || !data || typeof data !== "object" || typeof data.wispTabVolume !== "number") return;
          e.stopImmediatePropagation();
          setLevel(data.wispTabVolume);
        }, true);
      }
    })();
    """#
}
