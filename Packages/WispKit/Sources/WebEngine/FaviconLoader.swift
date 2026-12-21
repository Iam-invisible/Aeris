import AppKit
import BrowserCore
import ImageIO
import UniformTypeIdentifiers

/// Fetches and caches site icons (memory + small PNGs on disk), so restored tabs show their icon
/// without loading the page.
@MainActor
public final class FaviconLoader {
    public static let shared = FaviconLoader()

    private let memory = NSCache<NSString, CGImage>()
    /// Hosts with no icon on disk, so asking again (every redraw of a suggestion row) doesn't touch the disk.
    /// Cleared for a host when its icon is fetched.
    private var misses = Set<String>()
    private let directory: URL
    private let session: URLSession

    /// Tell visible shortcuts when a tab discovers a sharper copy.
    public static let didImprove = Notification.Name("WispFaviconDidImprove")
    private struct UpgradeKey: Hashable {
        let origin: URL
        let session: ObjectIdentifier
    }
    private var upgrading: [UpgradeKey: Task<CGImage?, Never>] = [:]
    private var checked: [UpgradeKey: Date] = [:]

    init(directory: URL = Brand.applicationSupportURL.appendingPathComponent("Favicons", isDirectory: true)) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.timeoutIntervalForRequest = 8
        config.httpAdditionalHeaders = ["Accept": "image/*"]
        session = URLSession(configuration: config)
        memory.countLimit = 300
        memory.totalCostLimit = 12 * 1024 * 1024
    }

    /// Cached icon for a host, from memory or disk.
    public func cached(host: String?) -> CGImage? {
        guard let host, !host.isEmpty else { return nil }
        if let image = memory.object(forKey: host as NSString) { return image }
        guard !misses.contains(host) else { return nil }
        let file = fileURL(for: host)
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            misses.insert(host)
            return nil
        }
        memory.setObject(image, forKey: host as NSString, cost: image.bytesPerRow * image.height)
        return image
    }

    /// Only the in-memory cache: never touches the disk (for the launch path).
    public func memoryCached(host: String?) -> CGImage? {
        guard let host, !host.isEmpty else { return nil }
        return memory.object(forKey: host as NSString)
    }

    /// Recheck small legacy icons once per day per session. Coalesce split panes and concurrent windows.
    public func shortcut(for url: URL, through proxied: URLSession? = nil) async -> CGImage? {
        let candidates = SiteIconSource.candidates(for: url, shortcut: true)
        guard let host = url.host(), let origin = candidates.first else { return nil }
        let current = cached(host: host)
        guard quality(current) < SiteIconImage.limit else { return current }
        let key = UpgradeKey(origin: origin, session: ObjectIdentifier(proxied ?? session))
        if let task = upgrading[key] { return await task.value }
        if let next = checked[key], next > .now { return current }
        let task = Task {
            await load(candidates: candidates, host: host, through: proxied)
        }
        upgrading[key] = task
        let image = await task.value
        upgrading[key] = nil
        if checked.count >= 256 { checked.removeAll(keepingCapacity: true) }
        checked[key] = Date.now.addingTimeInterval(image == nil ? 600 : 86_400)
        return image
    }

    /// Use the Space's existing route. Late responses from a smaller tab icon cannot downgrade a shortcut.
    public func load(candidates: [URL], host: String, through proxied: URLSession? = nil) async -> CGImage? {
        var best = cached(host: host)
        for url in candidates {
            guard !Task.isCancelled, quality(best) < SiteIconImage.limit else { break }
            var request = URLRequest(url: url)
            request.setValue("image/*", forHTTPHeaderField: "Accept")
            request.httpShouldHandleCookies = false
            guard let (data, response) = try? await (proxied ?? session).data(for: request) else { continue }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { continue }
            guard let image = SiteIconImage.decode(data) else { continue }
            // Another tab may have improved the same host while this request was in flight.
            if let newer = cached(host: host), quality(newer) > quality(best) { best = newer }
            if quality(image) > quality(best) {
                best = image
                memory.setObject(image, forKey: host as NSString, cost: image.bytesPerRow * image.height)
                misses.remove(host)
                writePNG(image, to: fileURL(for: host))
                NotificationCenter.default.post(name: Self.didImprove, object: host)
            }
        }
        return cached(host: host) ?? best
    }

    private func quality(_ image: CGImage?) -> Int {
        guard let image else { return 0 }
        return min(image.width, image.height)
    }

    private func fileURL(for host: String) -> URL {
        let safe = host.replacingOccurrences(of: "/", with: "_")
        return directory.appendingPathComponent(safe).appendingPathExtension("png")
    }

    private func writePNG(_ image: CGImage, to url: URL) {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }
}
