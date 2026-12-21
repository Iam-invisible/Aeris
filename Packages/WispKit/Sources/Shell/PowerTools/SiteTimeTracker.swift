import AppKit
import BrowserCore
import Foundation
import Observation
import WebEngine

/// Daily site limits: counts time on limited sites while their page is in front, and says when one runs out.
///
/// Runs only while a limit is set (and Focus is on): a check every 15 seconds that reads the front window's
/// page address. The counts are kept for today only (in UserDefaults), for limited sites only.
@MainActor
@Observable
final class SiteTimeTracker {
    private(set) var ledger: SiteTimeLedger
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var loop: Task<Void, Never>?
    /// The front window and its page, when Wisp is the app in front (AppController).
    @ObservationIgnored var frontPage: () -> (model: BrowserWindowModel, url: URL)? = { nil }
    /// A site's time just ran out while its page was in front.
    @ObservationIgnored var onTimeUp: (BrowserWindowModel, SiteTimeLimit) -> Void = { _, _ in }

    static let tick: TimeInterval = 15
    private static let key = "wisp.siteTime.v1"

    init(settings: SettingsStore, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        ledger = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(SiteTimeLedger.self, from: $0) }
            ?? SiteTimeLedger()
    }

    var limits: [SiteTimeLimit] { settings.settings.siteLimits }

    func start() {
        guard loop == nil else { return }
        loop = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.tick), tolerance: .seconds(3))
                self?.count()
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    private func count() {
        guard NSApp.isActive, limitsApplyNow, let front = frontPage(),
              let limit = SiteTimeLimit.limit(for: front.url, in: limits) else { return }
        let ranOut = ledger.record(Self.tick, on: limit, at: .now)
        save()
        if ranOut || (ledger.isOver(limit, at: .now) && front.model.timeUp == nil) { onTimeUp(front.model, limit) }
    }

    /// What a limited site shows once its time is up, or nil while there's time left.
    func block(for url: URL) -> FocusBlock? {
        guard limitsApplyNow, let limit = SiteTimeLimit.limit(for: url, in: limits), ledger.isOver(limit, at: .now) else { return nil }
        let minutes = Int(ledger.allowance(limit, at: .now) / 60)
        return FocusBlock(
            icon: "🌬️", title: "That's your time for today",
            message: "You've had your \(minutes) minutes on \(limit.site). It starts over at midnight.",
            allowTitle: "Five more minutes")
    }

    /// Limits apply all day, or only in school hours when Study sessions has a schedule on (Settings ▸ Tools).
    private var limitsApplyNow: Bool {
        let current = settings.settings
        return !current.isEnabled(.studySessions) || current.study.schoolHours.limitsApply(at: .now)
    }

    /// Whether `url` is a limited site that's out of time (so "Five more minutes" applies).
    func isOutOfTime(_ url: URL) -> Bool { block(for: url) != nil }

    func takeMoreTime(for url: URL) {
        guard let limit = SiteTimeLimit.limit(for: url, in: limits) else { return }
        ledger.takeMoreTime(on: limit, at: .now)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ledger) { defaults.set(data, forKey: Self.key) }
    }
}

/// The blow-away on a page whose daily limit just ran out.
struct TimeUpState: Equatable, Identifiable {
    let id = UUID()
    let tabID: UUID
    let site: String
    let start: Date
}
