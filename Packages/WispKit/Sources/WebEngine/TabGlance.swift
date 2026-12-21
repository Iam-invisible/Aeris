import WebKit

/// Reads and controls the original tab for hover previews without creating a second browser session.
@MainActor
public enum TabGlance {
    public static func image(_ web: WKWebView, scrollingBy delta: CGFloat = 0) async -> NSImage? {
        guard web.bounds.width > 1, web.bounds.height > 1 else { return nil }
        if delta.isFinite, delta != 0 {
            _ = try? await web.callAsyncJavaScript("window.scrollBy(0, distance); return true",
                                                    arguments: ["distance": delta], in: nil, contentWorld: .defaultClient)
            try? await Task.sleep(for: .milliseconds(45))
        }
        guard !Task.isCancelled else { return nil }
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 340
        config.afterScreenUpdates = true
        return try? await web.takeSnapshot(configuration: config)
    }

    public static func togglePlayback(_ web: WKWebView) async -> Bool {
        (try? await web.callAsyncJavaScript("""
            const media = Array.from(document.querySelectorAll("video,audio"));
            const current = media.find(m => !m.paused && !m.ended) || media[0];
            if (!current) return false;
            if (!current.paused) { current.pause(); return true; }
            // A background stream can buffer indefinitely. Don't hold the preview open for it.
            return Promise.race([
                current.play().then(() => true, () => false),
                new Promise(resolve => setTimeout(() => resolve(!current.paused), 1200))
            ]);
            """, arguments: [:], in: nil, contentWorld: .defaultClient)) as? Bool ?? false
    }
}
