import Assistant
import BrowserCore
import Foundation

/// Asks the assistant for tab names one at a time, for every window, and remembers recent answers by
/// title. Restoring a session or waking a tab wakes many pages at once, so without this the model would get a
/// burst of requests (and repeat itself for titles it already named). Made the first time a tab is named.
@MainActor
final class TabNameQueue {
    static let shared = TabNameQueue()

    /// Title → short name, or nil when the model had nothing shorter. Errors aren't remembered.
    private var answers: [String: String?] = [:]
    private var tail: Task<Void, Never>?
    private let answerLimit = 300

    /// The answer already given for `title`: `.some(nil)` when the model had nothing shorter, nil when it
    /// hasn't been asked.
    func knownName(for title: String) -> String?? {
        answers[title]
    }

    /// A short name for `title`, or nil if there isn't a better one (or the model couldn't answer).
    func shortName(for title: String, host: String?) async -> String? {
        if let known = answers[title] { return known }
        let previous = tail
        let request = Task { @MainActor [weak self] () -> String? in
            await previous?.value
            if let known = self?.answers[title] { return known }
            do {
                let name = try await TabNamer.suggestion(for: title, host: host)
                self?.remember(name, for: title)
                return name
            } catch {
                return nil
            }
        }
        tail = Task { _ = await request.value }
        return await request.value
    }

    private func remember(_ name: String?, for title: String) {
        if answers.count >= answerLimit { answers.removeAll() }
        answers[title] = .some(name)
    }
}
