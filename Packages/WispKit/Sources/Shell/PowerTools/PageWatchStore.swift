import AppKit
import BrowserCore
import Foundation
import Observation
import UserNotifications
import WebEngine

/// Page watch: the watched parts of pages (`watches.json`), the background checks, and the notifications.
///
/// Made only when it's needed: at launch if there are watches (and the feature is on), otherwise when you
/// watch something. While nothing is due it's a single sleeping task; a check is one hidden page that's
/// thrown away right after.
@MainActor
@Observable
final class PageWatchStore {
    private(set) var watches: [PageWatch] = []
    /// The watch being checked right now, for Settings.
    private(set) var checking: UUID?

    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private let notifier: PageWatchNotifier

    static var defaultFileURL: URL { Brand.applicationSupportURL.appendingPathComponent("watches.json") }

    init(fileURL: URL = PageWatchStore.defaultFileURL, open: @escaping @MainActor (URL) -> Void) {
        self.fileURL = fileURL
        notifier = PageWatchNotifier(open: open)
        watches = (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode(PageWatchesFile.self, from: $0) }?.watches ?? []
        UNUserNotificationCenter.current().delegate = notifier
    }

    var isFull: Bool { watches.count >= PageWatchSchedule.maxWatches }

    /// Starts watching what was picked. Asks for permission to send notifications the first time.
    func add(url: URL, title: String, pick: PageWatchScript.Pick) -> PageWatch? {
        guard !isFull else { return nil }
        let watch = PageWatch(url: url, selector: pick.selector, title: title.isEmpty ? (url.host() ?? "") : title,
                              value: pick.text)
        watches.append(watch)
        save()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        start()
        return watch
    }

    func remove(_ id: UUID) {
        watches.removeAll { $0.id == id }
        save()
        if watches.isEmpty { stop() }
    }

    /// Checks one watch now (Settings' "Check now").
    func checkNow(_ id: UUID) {
        Task { await check(id) }
    }

    /// Runs the background checks while there are watches.
    func start() {
        guard loop == nil, !watches.isEmpty else { return }
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let wake = PageWatchSchedule.nextWake(self.watches) ?? .now.addingTimeInterval(PageWatchSchedule.interval)
                let wait = max(wake.timeIntervalSinceNow, 30)
                try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(min(wait / 4, 300)))
                guard !Task.isCancelled else { return }
                for id in PageWatchSchedule.due(self.watches, now: .now) {
                    guard !Task.isCancelled else { return }
                    await self.check(id)
                }
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    private func check(_ id: UUID) async {
        guard checking == nil, let watch = watches.first(where: { $0.id == id }) else { return }
        checking = id
        let found = await PageWatchChecker.read(watch.url, selector: watch.selector)
        checking = nil
        guard let index = watches.firstIndex(where: { $0.id == id }) else { return }
        if let previous = watches[index].record(found, at: .now) {
            notify(watches[index], was: previous)
        }
        save()
    }

    private func notify(_ watch: PageWatch, was previous: String) {
        let content = UNMutableNotificationContent()
        content.title = "Changed on \(Self.site(watch.url) ?? watch.title)"
        content.subtitle = watch.title
        content.body = PageWatchText.change(from: previous, to: watch.lastValue)
        content.userInfo = ["url": watch.url.absoluteString]
        content.sound = .default
        let request = UNNotificationRequest(identifier: "watch-\(watch.id.uuidString)-\(Int(Date().timeIntervalSince1970))",
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// "shop.example" for "https://www.shop.example/item".
    static func site(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(PageWatchesFile(watches: watches)) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}

/// Opens the watched page when you click its notification, and shows notifications while Wisp is in front.
@MainActor
final class PageWatchNotifier: NSObject, UNUserNotificationCenterDelegate {
    private let open: @MainActor (URL) -> Void

    init(open: @escaping @MainActor (URL) -> Void) {
        self.open = open
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        guard let string = response.notification.request.content.userInfo["url"] as? String,
              let url = URL(string: string) else { return }
        await MainActor.run { self.open(url) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
