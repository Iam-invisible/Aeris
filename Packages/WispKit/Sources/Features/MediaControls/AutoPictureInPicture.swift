import Foundation
import WebKit

/// The two "one thing at a time" helpers for video and sound: floating a playing video in picture in picture
/// when you switch away from its tab, and pausing what other tabs play when one starts.
///
/// Why scripts run on demand instead of a user script: nothing is installed in pages, so the helpers cost
/// nothing until a tab actually switches or starts playing. Commands the app runs with `callAsyncJavaScript`
/// count as a user gesture, which `requestPictureInPicture()` needs. Calls and other live streams (media whose
/// source is a `MediaStream`) are never paused or popped out.
@MainActor
public enum AutoPictureInPicture {
    /// Pops the playing video out, if there is one. Returns true when a video is now in picture in picture.
    @discardableResult
    public static func floatPlayingVideo(in webView: WKWebView) async -> Bool {
        let script = """
        return await (async () => {
          if (document.pictureInPictureElement) return true;
          const area = v => { const r = v.getBoundingClientRect(); return r.width * r.height; };
          const videos = [...document.querySelectorAll("video")].filter(v =>
            !v.paused && !v.ended && v.readyState > 2 && !v.srcObject && v.videoWidth > 0 && area(v) > 20000
            && !v.disablePictureInPicture);
          if (!videos.length) return false;
          const video = videos.sort((a, b) => area(b) - area(a))[0];
          try { await video.requestPictureInPicture(); return true; } catch (e) { return false; }
        })();
        """
        let value = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient)
        return (value as? Bool) ?? false
    }

    /// Brings a floated video back into its page (you came back to the tab).
    public static func bringBack(in webView: WKWebView) async {
        let script = """
        return await (async () => {
          if (document.pictureInPictureElement) { try { await document.exitPictureInPicture(); } catch (e) {} }
          return true;
        })();
        """
        _ = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient)
    }

    /// Pauses every video and audio element playing in the page's main frame (not calls or live streams).
    /// Returns how many were paused.
    @discardableResult
    public static func pauseMedia(in webView: WKWebView) async -> Int {
        let script = """
        let paused = 0;
        for (const media of document.querySelectorAll("video, audio")) {
          if (!media.paused && !media.ended && !media.srcObject) { media.pause(); paused += 1; }
        }
        return paused;
        """
        let value = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient)
        return (value as? Int) ?? 0
    }
}
