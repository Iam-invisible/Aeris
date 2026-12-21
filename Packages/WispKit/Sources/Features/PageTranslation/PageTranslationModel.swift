import Foundation
import Observation
// `TranslationSession` isn't `Sendable`, yet its async methods run off the main actor, so Swift 6 flags
// every call from here as "sending 'session'". It's safe: each session is used by one job, one awaited
// call at a time, and never stored past that job; this is exactly how Apple's API is meant to be used
// (a session handed to a `.translationTask` closure). `@preconcurrency` turns those checks off only for
// Translation's types.
@preconcurrency import Translation
import WebKit

/// Translates web pages in place with Apple's on-device Translation framework, one per browser window.
/// The app creates it lazily (the first time a page could be translated), places a `PageTranslationHost`
/// for it in the window, and reads `state(for:)` per tab. State is keyed by web view identity with weak
/// references only, so nothing here keeps a tab alive. One page translates at a time: starting another
/// cancels the previous one (and puts that page back the way it was).
@MainActor @Observable
public final class PageTranslationModel {
    /// The language pages are translated into (default: the user's first preferred language).
    public var targetLanguage: Locale.Language

    /// What the host's `.translationTask` watches. Setting or invalidating it hands the host a new session.
    private(set) var configuration: TranslationSession.Configuration?

    private var entries: [ObjectIdentifier: Entry] = [:]
    @ObservationIgnored private var job: PageTranslationJob?
    /// The job waiting for the host to provide a session.
    @ObservationIgnored private var jobAwaitingSession: PageTranslationJob?

    private struct Entry {
        weak var webView: WKWebView?
        var state: PageTranslationState
    }

    public init() {
        targetLanguage = Locale.preferredLanguages.first.map(Locale.Language.init(identifier:)) ?? Locale.current.language
    }

    // MARK: Reading state

    private func state(forKey key: ObjectIdentifier) -> PageTranslationState {
        entries[key]?.state ?? .idle
    }

    public func state(for webView: WKWebView) -> PageTranslationState {
        guard let entry = entries[ObjectIdentifier(webView)], entry.webView === webView else { return .idle }
        return entry.state
    }

    public func detectLanguage(in webView: WKWebView) async -> Locale.Language? {
        await PageLanguageDetector.detect(in: webView)
    }

    /// True when `language` differs from the target and the pair is supported (installed or downloadable).
    public func canTranslate(from language: Locale.Language) async -> Bool {
        guard !PageLanguageDetector.isSameLanguage(language, targetLanguage) else { return false }
        return await availability(from: language) != .unsupported
    }

    /// Whether `language` → `targetLanguage` is installed, downloadable or unsupported.
    public func availability(from language: Locale.Language) async -> PageTranslationAvailability {
        await PageTranslationAvailability.check(from: language, to: targetLanguage)
    }

    // MARK: Actions

    /// Translates the page into `targetLanguage`. With `source` nil the page's language is detected.
    public func translate(_ webView: WKWebView, from source: Locale.Language?) {
        let previous = job
        // A new run on the same page restores it itself before collecting text.
        cancel(previous, restore: previous?.key != ObjectIdentifier(webView))
        let job = PageTranslationJob(webView: webView, source: source, target: targetLanguage)
        self.job = job
        setState(.preparing, for: job)
        job.task = Task { [weak self] in await self?.start(job) }
    }

    public func showOriginal(_ webView: WKWebView) {
        let key = ObjectIdentifier(webView)
        if let job, job.key == key {
            cancel(job, restore: true)
        } else {
            Task { [weak webView] in
                guard let webView else { return }
                _ = try? await PageTranslationScript.restore(in: webView)
            }
        }
        entries[key] = nil
    }

    /// Call when the web view navigates to a new page or is torn down (state goes back to `.idle`).
    public func reset(_ webView: WKWebView) {
        showOriginal(webView)
    }

    // MARK: Running a job

    /// Checks the languages, then runs directly (macOS 26+, installed pair) or asks the host for a session.
    private func start(_ job: PageTranslationJob) async {
        if job.source == nil, let webView = job.webView {
            job.source = await PageLanguageDetector.detect(in: webView)
        }
        guard isCurrent(job) else { return }
        if let source = job.source {
            if PageLanguageDetector.isSameLanguage(source, job.target) {
                return finish(job, .failed(PageTranslationError.message(for: PageTranslationError.sameLanguage)))
            }
            let availability = await PageTranslationAvailability.check(from: source, to: job.target)
            guard isCurrent(job) else { return }
            switch availability {
            case .unsupported:
                return finish(job, .failed(PageTranslationError.message(for: PageTranslationError.unsupported)))
            case .downloadable:
                job.needsDownload = true
            case .installed:
                if #available(macOS 26.0, *) {
                    return await run(job, with: TranslationSession(installedSource: source, target: job.target))
                }
            }
        }
        // Hand over to the host's `.translationTask`. Same pair again → invalidate to get a fresh session.
        jobAwaitingSession = job
        if var current = configuration, current.source == job.source, current.target == job.target {
            current.invalidate()
            configuration = current
        } else {
            configuration = TranslationSession.Configuration(source: job.source, target: job.target)
        }
    }

    /// Called by `PageTranslationHost` with the session SwiftUI provides.
    func run(with session: TranslationSession) async {
        guard let job = jobAwaitingSession else { return }
        jobAwaitingSession = nil
        guard isCurrent(job) else { return }
        await run(job, with: session)
    }

    private func run(_ job: PageTranslationJob, with session: TranslationSession) async {
        guard let webView = job.webView else { return }
        let translator = PageTextTranslator(webView: webView)
        job.translator = translator
        var detected: Locale.Language?
        do {
            if job.needsDownload {
                try await session.prepareTranslation()
            }
            // Runs until "Show original", another translation or the page goes away: text scrolled into view
            // later is translated too. The state says "translated" once the view has caught up.
            try await translator.run(translate: { segments in
                let (result, language) = try await Self.translations(of: segments, using: session)
                if detected == nil { detected = language }
                return result
            }, isCancelled: { [weak self, weak job] in
                guard let self, let job else { return true }
                return !self.isCurrent(job)
            }, progress: { [weak self, weak job] progress in
                guard let self, let job, self.isCurrent(job) else { return }
                if case .translated = self.state(forKey: job.key) { return }
                self.setState(.translating(progress: progress), for: job)
            }, caughtUp: { [weak self, weak job] in
                guard let self, let job, self.isCurrent(job) else { return }
                let source = job.source ?? detected ?? session.sourceLanguage ?? Locale.Language(identifier: "und")
                self.setState(.translated(from: source, to: job.target), for: job)
            }, isVisible: { [weak webView] in
                // A background tab's web view is out of the window; a covered window isn't visible either.
                webView?.window?.occlusionState.contains(.visible) ?? false
            }, keepsWatching: true)
            guard isCurrent(job) else { return }
            let source = job.source ?? detected ?? session.sourceLanguage ?? Locale.Language(identifier: "und")
            finish(job, .translated(from: source, to: job.target))
        } catch {
            // A superseded job was already cleaned up by `cancel`.
            guard isCurrent(job) else { return }
            await translator.restore()
            guard isCurrent(job) else { return }
            finish(job, error is CancellationError ? .idle : .failed(PageTranslationError.message(for: error)))
        }
    }

    /// One batch through the session; translations come back keyed by segment id (`clientIdentifier`).
    /// Nonisolated so the requests are built and sent in the same region as the session's call.
    nonisolated private static func translations(of segments: [PageTextSegment], using session: TranslationSession)
        async throws -> (translations: [String: String], source: Locale.Language?) {
        let requests = segments.map { TranslationSession.Request(sourceText: $0.text, clientIdentifier: $0.id) }
        let responses = try await session.translations(from: requests)
        var result: [String: String] = [:]
        for response in responses {
            if let id = response.clientIdentifier { result[id] = response.targetText }
        }
        return (result, responses.first?.sourceLanguage)
    }

    // MARK: Helpers

    private func isCurrent(_ job: PageTranslationJob) -> Bool {
        self.job === job && !job.isCancelled && job.webView != nil
    }

    private func finish(_ job: PageTranslationJob, _ state: PageTranslationState) {
        setState(state, for: job)
        if self.job === job { self.job = nil }
    }

    private func cancel(_ job: PageTranslationJob?, restore: Bool) {
        guard let job else { return }
        job.cancel()
        if jobAwaitingSession === job { jobAwaitingSession = nil }
        if self.job === job { self.job = nil }
        if restore, let translator = job.translator {
            Task { await translator.restore() }
        }
        if entries[job.key]?.webView === job.webView { entries[job.key] = nil }
    }

    private func setState(_ state: PageTranslationState, for job: PageTranslationJob) {
        guard let webView = job.webView else { return }
        // Drop entries for web views that are gone, so the table never grows with closed tabs.
        entries = entries.filter { $0.value.webView != nil }
        if state == .idle {
            entries[job.key] = nil
        } else {
            entries[job.key] = Entry(webView: webView, state: state)
        }
    }
}
