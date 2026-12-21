import AppKit
import BrowserCore
import Observation
import WebKit

/// One file being downloaded, or one in the downloads list from before. Observable so the downloads panel
/// updates live.
@MainActor
@Observable
public final class DownloadItem: Identifiable {
    public enum State: Equatable {
        case downloading
        case finished
        case failed(String)
        case cancelled
    }

    public let id: UUID
    public internal(set) var filename: String
    public internal(set) var destination: URL
    public let sourceURL: URL?
    public let started: Date
    public internal(set) var ended: Date?
    /// Downloaded in a private window: never written to the downloads list on disk.
    public let isPrivate: Bool
    /// The title of the page it came from, this session only (it helps suggest a better file name).
    public internal(set) var pageTitle: String?
    /// The initiating host can differ from the download CDN. Keep it in memory only.
    public internal(set) var pageOrigin: URL?

    public func allowsNaming(_ prefs: PrivacyPreferences) -> Bool {
        !prefs.protects(pageOrigin) && !prefs.protects(sourceURL)
    }
    /// The name before an automatic rename, so the list can offer Undo (this session only).
    public internal(set) var renamedFrom: String?
    public internal(set) var state: State = .downloading
    public internal(set) var completedBytes: Int64 = 0
    /// -1 when the server didn't say how big the file is.
    public internal(set) var totalBytes: Int64 = -1
    @ObservationIgnored weak var download: WKDownload?

    init(filename: String, destination: URL, sourceURL: URL?, isPrivate: Bool, download: WKDownload) {
        id = UUID()
        started = Date()
        self.filename = filename
        self.destination = destination
        self.sourceURL = sourceURL
        self.isPrivate = isPrivate
        self.download = download
    }

    /// An entry from the saved downloads list.
    init(record: DownloadRecord, isPrivate: Bool = false) {
        id = record.id
        filename = record.filename
        destination = record.destination
        sourceURL = record.sourceURL
        started = record.started
        ended = record.ended
        self.isPrivate = isPrivate
        completedBytes = record.bytes
        totalBytes = record.bytes
        state = switch record.outcome {
        case .finished: .finished
        case .failed: .failed(record.failureReason ?? "Unknown error")
        case .cancelled: .cancelled
        }
    }

    /// The saved form of a download that has ended, or nil while it's still going.
    var record: DownloadRecord? {
        let outcome: DownloadRecord.Outcome
        var reason: String?
        switch state {
        case .downloading: return nil
        case .finished: outcome = .finished
        case .failed(let message): outcome = .failed; reason = message
        case .cancelled: outcome = .cancelled
        }
        return DownloadRecord(id: id, filename: filename, destination: destination, sourceURL: sourceURL,
                              started: started, ended: ended ?? Date(), outcome: outcome, failureReason: reason,
                              bytes: max(completedBytes, 0))
    }

    /// Failed or cancelled, with an address to try again.
    public var canRetry: Bool {
        guard sourceURL != nil else { return false }
        switch state {
        case .failed, .cancelled: return true
        default: return false
        }
    }

    public var isActive: Bool { state == .downloading }

    /// 0...1, or nil when the size is unknown.
    public var fraction: Double? {
        guard totalBytes > 0 else { return nil }
        return min(Double(completedBytes) / Double(totalBytes), 1)
    }

    public func cancel() {
        guard isActive else { return }
        download?.cancel(nil)
        state = .cancelled
        ended = Date()
        DownloadManager.shared.itemEnded()
    }
}

/// Saves downloads to ~/Downloads, tracks their progress for the downloads panel, and bounces the
/// Dock's Downloads stack when they finish, like Safari. Files are quarantined automatically because
/// Info.plist sets `LSFileQuarantineEnabled`. Downloads that ended are kept in a small JSON list
/// (`DownloadsFile`) for as long as Settings ▸ General says; ones from private windows never are.
@MainActor
@Observable
public final class DownloadManager: NSObject, WKDownloadDelegate {
    public static let shared = DownloadManager()

    /// Newest first.
    public private(set) var items: [DownloadItem] = []
    @ObservationIgnored private var byDownload: [ObjectIdentifier: DownloadItem] = [:]
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var file: DownloadsFile?
    @ObservationIgnored private var retention: DownloadsRetention = .oneMonth
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Starts a download of an address again (Retry), in a private window if the first try was in one.
    /// Set by the app, which picks a web view to use.
    @ObservationIgnored public var retry: ((_ url: URL, _ isPrivate: Bool) -> Void)?

    /// Reads the saved list and starts keeping it. Called once at launch.
    /// Called when a download finishes (the app uses it to name files automatically, when that's on).
    @ObservationIgnored public var onFinish: ((DownloadItem) -> Void)?

    public func configure(file: DownloadsFile, retention: DownloadsRetention) {
        self.file = file
        self.retention = retention
        let saved = DownloadsFile.pruned(file.load(), retention: retention, now: Date())
        let known = Set(items.map(\.id))
        items += saved.filter { !known.contains($0.id) }.map { DownloadItem(record: $0) }
    }

    /// Applies a new Settings ▸ General choice: expired entries leave the list at once.
    public func setRetention(_ retention: DownloadsRetention) {
        guard retention != self.retention else { return }
        self.retention = retention
        if let maxAge = retention.maxAge {
            let cutoff = Date().addingTimeInterval(-maxAge)
            items.removeAll { !$0.isActive && ($0.ended ?? .distantFuture) < cutoff }
        }
        scheduleSave()
    }

    /// Forgets downloads made in private windows (the files stay), when the last private window closes.
    public func forgetPrivateDownloads() {
        items.removeAll { $0.isPrivate && !$0.isActive }
    }

    /// Writes the list now; at quit, "When Wisp quits" empties it.
    public func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard let file else { return }
        let records = retention == .untilQuit ? [] : items.filter { !$0.isPrivate }.compactMap(\.record)
        try? file.save(DownloadsFile.pruned(records, retention: retention == .untilQuit ? .forever : retention,
                                            now: Date()))
    }

    func itemEnded() { scheduleSave() }

    /// An image dragged as pixels has no download URL. Save a PNG and include it in the normal list.
    public func saveDroppedImage(_ png: Data, isPrivate: Bool) throws {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let url = Self.uniqueURL(in: folder, for: "Image.png")
        try png.write(to: url, options: .withoutOverwriting)
        let record = DownloadRecord(filename: url.lastPathComponent, destination: url, sourceURL: nil,
                                    started: .now, ended: .now, outcome: .finished, bytes: Int64(png.count))
        items.insert(DownloadItem(record: record, isPrivate: isPrivate), at: 0)
        scheduleSave()
    }

    /// Takes over a download a web view started. Whether it's private is read now, while the web view still
    /// exists: a tab that only produced a download closes itself right after.
    public func adopt(_ download: WKDownload, from webView: WKWebView?) {
        if let webView, !webView.configuration.websiteDataStore.isPersistent {
            privateDownloads.insert(ObjectIdentifier(download))
        }
        if let webView {
            let origin = webView.url?.host.flatMap { URL(string: "https://" + $0) }
            pageTitles[ObjectIdentifier(download)] = (webView.title, origin)
        }
        download.delegate = self
    }

    @ObservationIgnored private var privateDownloads: Set<ObjectIdentifier> = []
    @ObservationIgnored private var pageTitles: [ObjectIdentifier: (String?, URL?)] = [:]

    private func scheduleSave() {
        guard file != nil, saveTask == nil else { return }
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    public var activeItems: [DownloadItem] { items.filter(\.isActive) }

    /// Combined progress of everything in flight, for the toolbar ring. Nil when nothing is downloading.
    public var overallFraction: Double? {
        let active = activeItems
        guard !active.isEmpty else { return nil }
        let total = active.reduce(Int64(0)) { $0 + max($1.totalBytes, 0) }
        guard total > 0 else { return 0 }
        return Double(active.reduce(Int64(0)) { $0 + $1.completedBytes }) / Double(total)
    }

    public func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                         suggestedFilename: String) async -> URL? {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let url = Self.uniqueURL(in: folder, for: suggestedFilename)
        let isPrivate = privateDownloads.remove(ObjectIdentifier(download)) != nil
            || download.webView.map { !$0.configuration.websiteDataStore.isPersistent } == true
        let item = DownloadItem(filename: url.lastPathComponent, destination: url,
                                sourceURL: download.originalRequest?.url ?? response.url, isPrivate: isPrivate,
                                download: download)
        item.totalBytes = response.expectedContentLength
        if let (title, origin) = pageTitles.removeValue(forKey: ObjectIdentifier(download)) {
            item.pageTitle = title
            item.pageOrigin = origin
        }
        byDownload[ObjectIdentifier(download)] = item
        items.insert(item, at: 0)
        startProgressUpdates()
        return url
    }

    public func downloadDidFinish(_ download: WKDownload) {
        guard let item = byDownload.removeValue(forKey: ObjectIdentifier(download)) else { return }
        item.state = .finished
        item.ended = Date()
        scheduleSave()
        if let size = try? item.destination.resourceValues(forKeys: [.fileSizeKey]).fileSize {
            item.completedBytes = Int64(size)
            item.totalBytes = Int64(size)
        }
        DistributedNotificationCenter.default().post(name: .init("com.apple.DownloadFileFinished"),
                                                     object: item.destination.path)
        onFinish?(item)
    }

    public func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        guard let item = byDownload.removeValue(forKey: ObjectIdentifier(download)) else { return }
        if item.state == .downloading {
            item.state = (error as NSError).code == NSURLErrorCancelled ? .cancelled : .failed(error.localizedDescription)
            item.ended = Date()
        }
        scheduleSave()
    }

    /// Forgets finished, failed and cancelled downloads (the files stay on disk), or only those that ended at or
    /// after `since`.
    public func clearInactive(since: Date? = nil) {
        items.removeAll { !$0.isActive && Self.ended($0, since: since) }
        scheduleSave()
    }

    /// How many finished, failed or cancelled downloads `clearInactive(since:)` would forget.
    public func inactiveCount(since: Date? = nil) -> Int {
        items.count { !$0.isActive && Self.ended($0, since: since) }
    }

    private static func ended(_ item: DownloadItem, since: Date?) -> Bool {
        guard let since else { return true }
        return (item.ended ?? item.started) >= since
    }

    public func remove(_ item: DownloadItem) {
        guard !item.isActive else { return }
        items.removeAll { $0 === item }
        scheduleSave()
    }

    /// Downloads a failed or cancelled file again; the old entry is replaced by the new one.
    public func retry(_ item: DownloadItem) {
        guard item.canRetry, let url = item.sourceURL, let retry else { return }
        remove(item)
        retry(url, item.isPrivate)
    }

    /// Renames a finished file on disk (an assistant suggestion) and keeps the list in step.
    /// - Parameter undoable: remember the old name so the list can offer Undo.
    /// - Returns: false if the name is taken or the move failed.
    @discardableResult
    public func rename(_ item: DownloadItem, to name: String, undoable: Bool = false) -> Bool {
        guard item.state == .finished else { return false }
        let target = item.destination.deletingLastPathComponent().appendingPathComponent(name)
        guard !FileManager.default.fileExists(atPath: target.path),
              (try? FileManager.default.moveItem(at: item.destination, to: target)) != nil else { return false }
        let previous = item.filename
        item.destination = target
        item.filename = name
        item.renamedFrom = undoable ? previous : nil
        scheduleSave()
        return true
    }

    /// Puts back the name an automatic rename replaced.
    @discardableResult
    public func undoRename(_ item: DownloadItem) -> Bool {
        guard let previous = item.renamedFrom else { return false }
        return rename(item, to: previous)
    }

    /// Polls `WKDownload.progress` a few times a second, only while something is downloading.
    /// Simpler and cheaper than KVO-ing every Progress across threads.
    private func startProgressUpdates() {
        guard progressTask == nil else { return }
        progressTask = Task { @MainActor [weak self] in
            while let self, !self.byDownload.isEmpty {
                for item in self.byDownload.values {
                    guard let progress = item.download?.progress else { continue }
                    item.completedBytes = progress.completedUnitCount
                    if progress.totalUnitCount > 0 { item.totalBytes = progress.totalUnitCount }
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
            self?.progressTask = nil
        }
    }

    /// "file.zip" → "file (1).zip" if needed. Strips path separators from server-provided names.
    static func uniqueURL(in folder: URL, for suggested: String) -> URL {
        var name = suggested.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        if name.isEmpty || name.hasPrefix(".") { name = "download" + name }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appendingPathComponent(name)
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            let numbered = ext.isEmpty ? "\(base) (\(counter))" : "\(base) (\(counter)).\(ext)"
            candidate = folder.appendingPathComponent(numbered)
            counter += 1
        }
        return candidate
    }
}
