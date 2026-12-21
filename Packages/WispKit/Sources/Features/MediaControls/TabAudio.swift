import AppKit
import Foundation
import WebKit

/// Which tabs are making sound, and muting them. WebKit has no public API for either, so this uses two
/// long-standing WebKit SPIs that Safari relies on (`_isPlayingAudio`, observable with KVO, and
/// `_setPageMuted:`), each behind a `responds(to:)` check. If a future macOS drops them, `isSupported` is
/// false and the app hides the speaker button and the Mute command instead of showing ones that don't
/// work. See DECISIONS.md "Page tools".
@MainActor
public enum TabAudio {
    private static let playingKey = "_isPlayingAudio"
    private static let setMuted = NSSelectorFromString("_setPageMuted:")

    public static var isSupported: Bool {
        WKWebView.instancesRespond(to: NSSelectorFromString(playingKey)) && WKWebView.instancesRespond(to: setMuted)
    }

    /// Calls `onChange` (on the main actor) whenever the page starts or stops making sound, and once now.
    /// Keep the returned observer for as long as the web view lives.
    public static func observe(_ webView: WKWebView, onChange: @escaping @MainActor (Bool) -> Void) -> AudioObserver? {
        guard isSupported else { return nil }
        return AudioObserver(webView: webView, key: playingKey, onChange: onChange)
    }

    /// Mutes or unmutes everything the page plays (all frames, Web Audio included). Camera and microphone
    /// aren't affected.
    public static func setMuted(_ muted: Bool, in webView: WKWebView) {
        guard webView.responds(to: setMuted), let method = webView.method(for: setMuted) else { return }
        // `_setPageMuted:` takes a `_WKMediaMutedState` bit mask; bit 0 is "audio muted".
        typealias Setter = @convention(c) (AnyObject, Selector, UInt) -> Void
        unsafeBitCast(method, to: Setter.self)(webView, setMuted, muted ? 1 : 0)
    }
}

/// KVO on a web view's (private) "is playing audio" flag. Stops observing when deallocated.
@MainActor
public final class AudioObserver: NSObject {
    private weak var webView: WKWebView?
    private let key: String
    private let onChange: @MainActor (Bool) -> Void
    private var isObserving = false

    init(webView: WKWebView, key: String, onChange: @escaping @MainActor (Bool) -> Void) {
        self.webView = webView
        self.key = key
        self.onChange = onChange
        super.init()
        webView.addObserver(self, forKeyPath: key, options: [.initial, .new], context: nil)
        isObserving = true
    }

    /// Stops observing. Called automatically when the web view is torn down by `invalidate()` or deinit.
    public func invalidate() {
        guard isObserving else { return }
        isObserving = false
        webView?.removeObserver(self, forKeyPath: key)
    }

    isolated deinit {
        invalidate()
    }

    public override nonisolated func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                           change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        let playing = (change?[.newKey] as? Bool) ?? false
        // WebKit sends KVO on the main thread; hop explicitly so the callback is main-actor isolated.
        MainActor.assumeIsolated { onChange(playing) }
    }
}
