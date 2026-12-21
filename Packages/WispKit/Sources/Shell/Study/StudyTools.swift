import AppKit
import BrowserCore
import Foundation
import Observation
import Study
import UserNotifications
import WebEngine

/// The study tools every window shares: the flashcard decks, the study session (a Pomodoro-style timer on top
/// of Focus's blocking) and its weekly log. Made the first time one is used (or at launch, only to pick up a
/// session that was running when Wisp quit).
///
/// The session is two dates and a phase (`StudySession`), saved in UserDefaults, so it survives sleep and
/// relaunch. One task sleeps until the phase ends; nothing ticks while nobody looks (the indicator's own
/// `TimelineView` redraws the countdown).
@MainActor
@Observable
final class StudyTools {
    @ObservationIgnored let settings: SettingsStore
    /// Focus blocking needs another look (a work block started or ended).
    @ObservationIgnored var blockingChanged: () -> Void = {}

    private(set) var session: StudySession?
    private(set) var log: StudyLog

    /// The log with the running work block's time so far, for this week's chart (blocks are logged as they end).
    func logIncludingNow(at date: Date = .now) -> StudyLog {
        guard let session, session.studiedSoFar(at: date) > 0 else { return log }
        var log = log
        log.record(session.studiedSoFar(at: date), at: date)
        return log
    }
    /// The gentle notice shown in the indicator after a block or break ends.
    private(set) var notice: StudyNotice?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var loadedDecks: StudyDeckStore?
    @ObservationIgnored private var phaseTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    static let sessionKey = "wisp.study.session.v1"
    static let logKey = "wisp.study.log.v1"
    static var decksURL: URL { Brand.applicationSupportURL.appendingPathComponent("study-decks.json") }

    init(settings: SettingsStore, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        log = Self.loadLog(defaults)
        if settings.settings.isEnabled(.studySessions),
           let data = defaults.data(forKey: Self.sessionKey),
           let saved = try? JSONDecoder().decode(StudySession.self, from: data) {
            session = saved
            advance(notify: false)
        }
    }

    /// Whether a session was running when Wisp quit (read at launch without making anything).
    static func hasSavedSession(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.data(forKey: sessionKey) != nil
    }

    static func loadLog(_ defaults: UserDefaults = .standard) -> StudyLog {
        defaults.data(forKey: logKey).flatMap { try? JSONDecoder().decode(StudyLog.self, from: $0) } ?? StudyLog()
    }

    // MARK: Flashcards

    var decks: StudyDeckStore {
        if let loadedDecks { return loadedDecks }
        let store = StudyDeckStore(fileURL: Self.decksURL)
        loadedDecks = store
        return store
    }

    /// The decks if they're loaded, or nil without reading the file.
    var decksIfLoaded: StudyDeckStore? { loadedDecks }

    // MARK: Study session

    var isStudying: Bool { session != nil }

    func start() {
        guard settings.settings.isEnabled(.studySessions) else { return }
        session = StudySession(plan: settings.settings.study.plan, start: .now)
        notice = nil
        if settings.settings.study.notifiesAtEnd {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        changed()
    }

    func pause() {
        session?.pause(at: .now)
        changed()
    }

    func resume() {
        session?.resume(at: .now)
        changed()
    }

    /// Ends a work block early (counting the time spent), or a break (starting the next block).
    func skip() {
        guard var current = session else { return }
        log.record(current.skip(at: .now), at: .now)
        session = current
        notice = nil
        changed()
    }

    func startNextBlock() {
        session?.startNextBlock(at: .now)
        notice = nil
        changed()
    }

    func end() {
        guard let current = session else { return }
        log.record(current.studiedSoFar(at: .now), at: .now)
        session = nil
        notice = nil
        changed()
    }

    /// New lengths from Settings apply from the next phase.
    func planChanged(_ plan: StudyPlan) {
        session?.change(plan: plan)
        save()
    }

    func dismissNotice() {
        noticeTask?.cancel()
        notice = nil
    }

    /// Focus's check for a running work block, or nil when nothing should be blocked.
    func focusCheck(sites: Set<String>, allowed: @escaping () -> Set<String>) -> ((URL) -> FocusBlock?)? {
        let current = settings.settings
        guard let session, session.blocksDistractions, current.isEnabled(.studySessions),
              current.study.blocksSitesWhileStudying, !sites.isEmpty else { return nil }
        let ends = session.phaseEnds
        return { url in
            guard FocusBlocklist.isBlocked(url, sites: sites), !FocusBlocklist.isBlocked(url, sites: allowed()) else { return nil }
            let site = url.host().map(DarkPagesPolicy.site(for:)) ?? url.absoluteString
            let when = ends.map { "Your break starts at \($0.formatted(date: .omitted, time: .shortened))." } ?? ""
            return FocusBlock(icon: "📚", title: "You're studying",
                              message: "\(site) is on your list of distracting sites. \(when)", allowTitle: "Open anyway")
        }
    }

    /// Moves past phases that ended, records the study time and shows the notice.
    private func advance(notify: Bool = true) {
        guard var current = session else { return }
        let result = current.advance(to: .now)
        session = current
        log.record(result.studied, at: .now)
        if notify, let event = result.events.last {
            show(StudySession.notice(for: event, plan: current.plan))
        }
        if !result.events.isEmpty || result.studied > 0 { changed() } else { schedule() }
    }

    private func changed() {
        save()
        schedule()
        blockingChanged()
    }

    private func schedule() {
        phaseTask?.cancel()
        guard let ends = session?.phaseEnds else { return }
        phaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(ends.timeIntervalSinceNow, 0) + 0.2), tolerance: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.advance()
        }
    }

    private func show(_ text: (title: String, body: String)) {
        let notice = StudyNotice(title: text.title, body: text.body)
        self.notice = notice
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, self?.notice?.id == notice.id else { return }
            self?.notice = nil
        }
        // The indicator says it in Wisp; a notification only when you're in another app.
        guard settings.settings.study.notifiesAtEnd, !NSApp.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "wisp.study.\(notice.id)", content: content,
                                                                     trigger: nil))
    }

    private func save() {
        if let session, let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: Self.sessionKey)
        } else {
            defaults.removeObject(forKey: Self.sessionKey)
        }
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: Self.logKey) }
    }

    /// Study sessions were turned off: the session ends.
    func studySessionsTurnedOff() {
        if session != nil { end() }
    }

    func flush() {
        loadedDecks?.flush()
    }

    // MARK: Lecture mode's speeds

    /// Remembers a speed picked on a site, and gives pages opened from now on the new list.
    func rememberSpeed(_ rate: Double, for site: String) {
        let speeds = PlaybackSpeed.remember(rate, for: site, in: settings.settings.study.playbackSpeeds)
        guard speeds != settings.settings.study.playbackSpeeds else { return }
        settings.update { $0.study.playbackSpeeds = speeds }
        LectureSpeeds.reinstall(settings.settings)
    }
}

/// "Time for a break": what the indicator shows for a moment after a phase ends.
struct StudyNotice: Equatable, Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

/// Lecture mode's speed memory script and its message handler, installed while Lecture mode is on.
@MainActor
enum LectureSpeeds {
    private static var installed = false
    /// Where a picked speed goes (PowerTools' study tools).
    static var picked: (String, Double) -> Void = { _, _ in }

    static func apply(_ on: Bool, settings: BrowserSettings) {
        guard on != installed else { return }
        installed = on
        if on {
            WebProfile.setFeatureScript(PlaybackSpeedMemory.userScript(speeds: settings.study.playbackSpeeds),
                                        named: PlaybackSpeedMemory.scriptName)
            WebProfile.setFeatureMessageHandler(PlaybackSpeedMemory { site, rate in picked(site, rate) },
                                                named: PlaybackSpeedMemory.handlerName, in: PlaybackSpeedMemory.world)
        } else {
            WebProfile.setFeatureScript(nil, named: PlaybackSpeedMemory.scriptName)
            WebProfile.setFeatureMessageHandler(nil, named: PlaybackSpeedMemory.handlerName, in: PlaybackSpeedMemory.world)
        }
    }

    /// The remembered speeds changed: pages opened from now on get them.
    static func reinstall(_ settings: BrowserSettings) {
        guard installed else { return }
        WebProfile.setFeatureScript(PlaybackSpeedMemory.userScript(speeds: settings.study.playbackSpeeds),
                                    named: PlaybackSpeedMemory.scriptName)
    }
}

extension PowerTools {
    /// Study tools in step with Settings: Lecture mode's speed script, and a study session picked up after a
    /// relaunch (or ended when Study sessions is turned off).
    func applyStudy(disabled: Set<BrowserFeature>) {
        ExplainMenu.install()
        LectureSpeeds.picked = { [weak self] site, rate in self?.study.rememberSpeed(rate, for: site) }
        LectureSpeeds.apply(!disabled.contains(.lectureMode), settings: settings.settings)
        if disabled.contains(.studySessions) {
            studyIfLoaded?.studySessionsTurnedOff()
        } else if studyIfLoaded == nil, StudyTools.hasSavedSession() {
            _ = study
            applyFocusBlocking()
        }
    }
}
