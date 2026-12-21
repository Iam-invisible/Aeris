import CoreGraphics
import Foundation
import WebKit

/// Makes a page's video player fill the page, for Wisp's video window (the tab's page moved into a small
/// floating window), and puts it back.
///
/// Why the player and not just the `<video>`: the player (the highest box around the video that's still about
/// its size) holds the site's own controls, captions and menus, so those keep working in the small window. It's
/// pinned over the whole page with one constructed style sheet (not a `<style>` tag, so a page's
/// Content-Security-Policy can't block it) and data attributes; undoing it removes both. Runs on demand in Wisp's
/// own script world, so nothing is installed in pages.
@MainActor
public enum VideoWindowScript {
    /// What `enter` found.
    public struct Video: Equatable, Sendable {
        /// The video's own size in pixels (zero until its first frame is known).
        public var size: CGSize
        public var isPlaying: Bool
    }

    /// Pins the page's main video player over the whole page. With `playingOnly`, only a video that's playing
    /// counts (switching away from a tab); otherwise the largest one, playing first. Returns nil when there's no
    /// such video.
    public static func enter(in webView: WKWebView, playingOnly: Bool = false) async -> Video? {
        let script = """
        const area = v => { const r = v.getBoundingClientRect(); return r.width * r.height; };
        const videos = [...document.querySelectorAll("video")].filter(v => !v.srcObject && area(v) > 4000
          && (!playingOnly || (!v.paused && !v.ended && v.readyState > 2)));
        if (!videos.length) return null;
        const score = v => (v.paused ? 0 : 2) + (v.readyState > 0 ? 1 : 0);
        const video = videos.sort((a, b) => score(b) - score(a) || area(b) - area(a))[0];
        for (const el of document.querySelectorAll("[data-wisp-video-host], [data-wisp-video-chain], [data-wisp-video-inner], [data-wisp-video]")) {
          el.removeAttribute("data-wisp-video-host");
          el.removeAttribute("data-wisp-video-chain");
          el.removeAttribute("data-wisp-video-inner");
          el.removeAttribute("data-wisp-video");
        }
        // The player: climb while the box is the video's size (controls and captions live in it). A box wider
        // or taller than the video counts only if it's positioned (a player with black bars), not a plain
        // column; collapsed wrappers in between (no height of their own) are stepped over. Stop at the first
        // positioned box that also holds the site's controls: same-size boxes above it are layout slots that a
        // site may hide or swap when the page gets narrow (YouTube moves its player out of #player).
        const vr = video.getBoundingClientRect();
        const same = (a, b) => Math.abs(a - b) <= 6;
        const bars = (a, b) => a >= b - 6 && a <= b * 1.5;
        const positioned = el => getComputedStyle(el).position !== "static";
        const holdsControls = el => [...el.children].some(c => c !== video && !c.contains(video)
          && c.getBoundingClientRect().width > 0);
        let host = video;
        for (let el = video.parentElement; el && el !== document.body && el !== document.documentElement; el = el.parentElement) {
          const r = el.getBoundingClientRect();
          if (r.width < 2 || r.height < 2) continue;
          const sameBox = same(r.width, vr.width) && same(r.height, vr.height);
          const letterbox = (same(r.width, vr.width) && bars(r.height, vr.height))
            || (same(r.height, vr.height) && bars(r.width, vr.width));
          if (!sameBox && !(letterbox && positioned(el))) break;
          host = el;
          if (positioned(el) && holdsControls(el)) break;
        }
        video.setAttribute("data-wisp-video", "");
        host.setAttribute("data-wisp-video-host", "");
        // Wrappers between the player and the video fill the player too (YouTube's has no height of its own).
        for (let el = video.parentElement; el && el !== host; el = el.parentElement) el.setAttribute("data-wisp-video-inner", "");
        // Everything above the player loses what would trap a fixed box. Sites move their player around as the
        // window resizes, so the marks follow it while it floats.
        const markChain = () => {
          for (const el of document.querySelectorAll("[data-wisp-video-chain]")) el.removeAttribute("data-wisp-video-chain");
          for (let el = host.parentElement; el; el = el.parentElement) el.setAttribute("data-wisp-video-chain", "");
        };
        markChain();
        window.__wispVideoWatch?.disconnect();
        const watch = new MutationObserver(() => {
          if (!host.isConnected) return;
          for (let el = host.parentElement; el; el = el.parentElement) {
            if (!el.hasAttribute("data-wisp-video-chain")) { markChain(); return; }
          }
        });
        watch.observe(document.documentElement, { childList: true, subtree: true });
        window.__wispVideoWatch = watch;
        if (!window.__wispVideoSheet) {
          const sheet = new CSSStyleSheet();
          sheet.replaceSync(`
            html[data-wisp-video-chain], html[data-wisp-video-chain] > body { overflow: hidden !important; }
            [data-wisp-video-chain] { transform: none !important; filter: none !important;
              backdrop-filter: none !important; perspective: none !important; contain: none !important;
              container-type: normal !important; content-visibility: visible !important;
              will-change: auto !important; clip-path: none !important; mask: none !important;
              opacity: 1 !important; z-index: 2147483647 !important; }
            [data-wisp-video-host] { position: fixed !important; inset: 0 !important; width: 100vw !important;
              height: 100vh !important; min-width: 0 !important; min-height: 0 !important;
              max-width: none !important; max-height: none !important; margin: 0 !important;
              transform: none !important; border-radius: 0 !important; z-index: 2147483647 !important;
              background: #000 !important; }
            [data-wisp-video-inner] { width: 100% !important; height: 100% !important; max-width: none !important;
              max-height: none !important; transform: none !important; }
            [data-wisp-video] { width: 100% !important; height: 100% !important; left: 0 !important;
              top: 0 !important; max-width: none !important; max-height: none !important;
              object-fit: contain !important; transform: none !important; }
          `);
          window.__wispVideoSheet = sheet;
        }
        if (!document.adoptedStyleSheets.includes(window.__wispVideoSheet)) {
          document.adoptedStyleSheets = [...document.adoptedStyleSheets, window.__wispVideoSheet];
        }
        // Players size their video from the window; tell them it changed.
        window.dispatchEvent(new Event("resize"));
        return { width: video.videoWidth, height: video.videoHeight, playing: !video.paused && !video.ended };
        """
        let value = try? await webView.callAsyncJavaScript(script, arguments: ["playingOnly": playingOnly],
                                                           contentWorld: .defaultClient)
        guard let found = value as? [String: Any] else { return nil }
        let width = (found["width"] as? NSNumber)?.doubleValue ?? 0
        let height = (found["height"] as? NSNumber)?.doubleValue ?? 0
        return Video(size: CGSize(width: width, height: height), isPlaying: (found["playing"] as? Bool) ?? false)
    }

    /// Puts the player back in the page. With `pause`, the video stops too (the window was closed).
    public static func exit(in webView: WKWebView, pause: Bool = false) async {
        let script = """
        const video = document.querySelector("[data-wisp-video]");
        if (pause && video && !video.paused) video.pause();
        window.__wispVideoWatch?.disconnect();
        window.__wispVideoWatch = null;
        for (const el of document.querySelectorAll("[data-wisp-video-host], [data-wisp-video-chain], [data-wisp-video-inner], [data-wisp-video]")) {
          el.removeAttribute("data-wisp-video-host");
          el.removeAttribute("data-wisp-video-chain");
          el.removeAttribute("data-wisp-video-inner");
          el.removeAttribute("data-wisp-video");
        }
        if (window.__wispVideoSheet) {
          document.adoptedStyleSheets = document.adoptedStyleSheets.filter(s => s !== window.__wispVideoSheet);
        }
        window.dispatchEvent(new Event("resize"));
        if (video) video.scrollIntoView({ block: "center" });
        return true;
        """
        _ = try? await webView.callAsyncJavaScript(script, arguments: ["pause": pause], contentWorld: .defaultClient)
    }
}
