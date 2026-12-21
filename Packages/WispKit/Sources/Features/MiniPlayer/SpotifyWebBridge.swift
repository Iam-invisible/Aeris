import BrowserCore
import Foundation
import WebKit

/// Lets the mini player follow and control Spotify's web player (open.spotify.com) in a Wisp tab, the way it
/// follows the Spotify app.
///
/// A small script in Wisp's own content world (the page can't see or call it) runs only on open.spotify.com.
/// Once a second it reads the page's media session (title, artist, album, cover) and the player bar (position,
/// length, shuffle, repeat) and reports only when something changed, or when the position jumped (a scrub).
/// Controls press the player bar's own buttons. The bar is found by Spotify's `data-testid` names; if Spotify
/// renames them, the song still shows (from the media session) and the buttons do nothing.
public final class SpotifyWebBridge: NSObject, WKScriptMessageHandlerWithReply {
    public static let scriptName = "wisp.spotifyWeb"
    public static let handlerName = "wispSpotify"
    public static let world = WKContentWorld.world(name: "wisp.miniPlayer")

    private weak var player: SpotifyPlayer?

    public init(player: SpotifyPlayer) {
        self.player = player
    }

    public static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    public func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                                      replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        defer { replyHandler(nil, nil) }
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == "open.spotify.com",
              let webView = message.webView, let body = message.body as? [String: Any] else { return }
        player?.receivedWeb(body, from: webView)
    }

    enum Command: String {
        case playPause, next, previous, shuffle, `repeat`
    }

    static func perform(_ command: Command, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript("return window.__wispSpotify ? window.__wispSpotify.command(name) : false;",
                                                   arguments: ["name": command.rawValue], in: nil, contentWorld: world)
    }

    static func seek(toFraction fraction: Double, in webView: WKWebView) async {
        _ = try? await webView.callAsyncJavaScript("return window.__wispSpotify ? window.__wispSpotify.seek(fraction) : false;",
                                                   arguments: ["fraction": min(max(fraction, 0), 1)], in: nil,
                                                   contentWorld: world)
    }

    static let source = #"""
    (() => {
      if (location.hostname !== "open.spotify.com" || window.__wispSpotify) return;
      // Spotify can keep more than one copy of a control in the page (a hidden layout); the one on screen wins.
      const q = id => {
        const all = [...document.querySelectorAll(`[data-testid="${id}"]`)];
        return all.find(node => node.getClientRects().length > 0) || all[0] || null;
      };
      const visible = selector => {
        const all = [...document.querySelectorAll(selector)];
        return all.find(node => node.getClientRects().length > 0) || all[0] || null;
      };
      // Shuffle and repeat by their test IDs, by any test ID naming them (Spotify renamed shuffle's for Smart
      // Shuffle), or by place: the buttons just outside skip back and skip forward.
      const beside = (id, step) => {
        const anchor = q(id);
        if (!anchor) return null;
        const all = [...document.querySelectorAll("button")].filter(node => node.getClientRects().length > 0);
        const index = all.indexOf(anchor);
        return index < 0 ? null : all[index + step] || null;
      };
      const control = name => {
        if (name === "shuffle") return q("control-button-shuffle") || visible('[data-testid*="shuffle" i]')
          || beside("control-button-skip-back", -1);
        if (name === "repeat") return q("control-button-repeat") || visible('[data-testid*="repeat" i]')
          || beside("control-button-skip-forward", 1);
        return null;
      };
      const seconds = text => {
        if (!text) return null;
        const parts = text.trim().replace("-", "").split(":").map(Number);
        return parts.some(Number.isNaN) ? null : parts.reduce((total, part) => total * 60 + part, 0);
      };
      // Spotify's shuffle and repeat labels say what the next press does: "Enable Shuffle" / "Enable repeat"
      // while off; "Enable Smart Shuffle", "Disable Shuffle", "Enable repeat one" or "Disable repeat" while on.
      // The label can come from aria-label, aria-labelledby, a title or hidden text, so all are read. Without a
      // label (another language), aria-checked/aria-pressed, then Spotify's green, decide.
      const labelOf = button => {
        const by = button.getAttribute("aria-labelledby");
        const named = by && by.split(/\s+/).map(id => document.getElementById(id))
          .filter(Boolean).map(node => node.textContent).join(" ");
        return [button.getAttribute("aria-label"), named, button.getAttribute("title"), button.textContent]
          .map(text => (text || "").trim().toLowerCase())
          .find(text => /shuffle|repeat/.test(text)) || "";
      };
      const isGreen = node => {
        const match = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(getComputedStyle(node).color || "");
        if (!match) return false;
        const [r, g, b] = match.slice(1).map(Number);
        return g > 150 && g > r * 1.6 && g > b * 1.3;
      };
      const isOn = button => {
        if (!button) return null;
        const label = labelOf(button);
        if (label) return !/^enable (shuffle|repeat)\b(?! one)/.test(label);
        const checked = button.getAttribute("aria-checked") || button.getAttribute("aria-pressed");
        if (checked) return checked !== "false";
        return isGreen(button);
      };
      const read = () => {
        const session = navigator.mediaSession;
        const meta = session && session.metadata;
        if (!meta || !meta.title) return null;
        const button = q("control-button-playpause");
        const label = ((button && button.getAttribute("aria-label")) || "").toLowerCase();
        const playing = session.playbackState === "playing" || (session.playbackState !== "paused" && label === "pause");
        const artwork = [...(meta.artwork || [])]
          .sort((a, b) => (parseInt(b.sizes) || 0) - (parseInt(a.sizes) || 0))[0];
        const shuffle = control("shuffle"), repeat = control("repeat");
        return {
          title: meta.title, artist: meta.artist || "", album: meta.album || "", artwork: artwork ? artwork.src : "",
          playing,
          position: seconds(q("playback-position") && q("playback-position").textContent),
          duration: seconds(q("playback-duration") && q("playback-duration").textContent),
          shuffle: isOn(shuffle),
          repeat: isOn(repeat),
        };
      };
      const post = state => { try { window.webkit.messageHandlers.wispSpotify.postMessage(state); } catch (e) {} };
      let last = null, lastAt = 0;
      const check = () => {
        const state = read(), now = Date.now();
        if (!state) { if (last) { last = null; post({ gone: true }); } return; }
        let changed = !last;
        if (last) {
          for (const key of ["title", "artist", "album", "artwork", "playing", "duration", "shuffle", "repeat"]) {
            if (state[key] !== last[key]) changed = true;
          }
          if (!changed && state.position != null && last.position != null) {
            const expected = last.position + (last.playing ? (now - lastAt) / 1000 : 0);
            if (Math.abs(state.position - expected) > 2.5) changed = true;
          }
        }
        if (changed) { last = state; lastAt = now; post(state); }
      };
      const buttons = { playPause: "control-button-playpause", next: "control-button-skip-forward",
                        previous: "control-button-skip-back", shuffle: "control-button-shuffle",
                        repeat: "control-button-repeat" };
      Object.defineProperty(window, "__wispSpotify", { value: {
        command(name) {
          const button = control(name) || (buttons[name] && q(buttons[name]));
          if (!button) return false;
          button.click();
          setTimeout(check, 350);
          return true;
        },
        seek(fraction) {
          const input = document.querySelector('[data-testid="playback-progressbar"] input[type="range"]');
          if (!input) return false;
          const min = Number(input.min) || 0, max = Number(input.max) || 0;
          if (max <= min) return false;
          input.value = String(min + (max - min) * fraction);
          input.dispatchEvent(new Event("input", { bubbles: true }));
          input.dispatchEvent(new Event("change", { bubbles: true }));
          setTimeout(check, 450);
          return true;
        },
      } });
      window.addEventListener("pagehide", () => { if (last) post({ gone: true }); });
      setInterval(check, 1000);
      check();
    })();
    """#
}
