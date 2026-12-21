import Foundation
import WebKit

/// Pops the page's main video out into a floating picture-in-picture window, or brings it back. Uses the
/// standard web API; commands the app runs with `evaluateJavaScript` count as a user gesture, which the
/// API requires.
@MainActor
public enum PictureInPicture {
    public enum Result: String, Sendable {
        case entered, exited, noVideo, notAllowed
    }

    /// Toggles picture in picture for the largest video in the main frame.
    public static func toggle(in webView: WKWebView) async -> Result {
        let script = """
        return await (async () => {
          if (document.pictureInPictureElement) { await document.exitPictureInPicture(); return "exited"; }
          const videos = [...document.querySelectorAll("video")].filter(v => v.readyState > 0);
          if (!videos.length) return "noVideo";
          const area = v => { const r = v.getBoundingClientRect(); return r.width * r.height; };
          const video = videos.sort((a, b) => (b.paused ? 0 : 1) - (a.paused ? 0 : 1) || area(b) - area(a))[0];
          try {
            await video.requestPictureInPicture();
            return "entered";
          } catch (e) {
            return "notAllowed";
          }
        })();
        """
        let value = try? await webView.callAsyncJavaScript(script, contentWorld: .defaultClient)
        return (value as? String).flatMap(Result.init(rawValue:)) ?? .notAllowed
    }
}
