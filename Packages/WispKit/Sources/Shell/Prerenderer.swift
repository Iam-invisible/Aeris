import BrowserCore
import Foundation
import WebEngine

/// Keeps at most one hidden, pre-loaded page for a window's command bar (the "Connect early and preload
/// pages" setting). Typing changes the candidate; a short debounce avoids loading a page per keystroke.
/// If the user opens that page, the window adopts the hidden tab and it appears instantly. Otherwise
/// it's thrown away when the command bar closes, so it never outlives the typing session.
@MainActor
final class Prerenderer {
    let profile: WebProfile
    private var current: TabWebController?
    private var currentKey: String?
    private var pending: Task<Void, Never>?

    init(profile: WebProfile) {
        self.profile = profile
    }

    /// Sets what should be pre-rendered (nil = nothing).
    func update(_ url: URL?, size: CGSize) {
        let key = url.map(URLInputResolver.normalizedKey)
        guard key != currentKey else { pending?.cancel(); return }
        pending?.cancel()
        guard let url else { cancel(); return }
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            self.discard()
            self.current = TabWebController.prerender(url, profile: self.profile, size: size)
            self.currentKey = key
        }
    }

    /// Hands over the hidden page if it's for `url`.
    func take(matching url: URL) -> TabWebController? {
        guard let current, currentKey == URLInputResolver.normalizedKey(url) else { return nil }
        self.current = nil
        currentKey = nil
        pending?.cancel()
        return current
    }

    func cancel() {
        pending?.cancel()
        discard()
    }

    private func discard() {
        current?.tearDown()
        current = nil
        currentKey = nil
    }
}
