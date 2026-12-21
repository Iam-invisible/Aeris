import BrowserCore
import Foundation
import Notes
import PageMemory
import Study
import WebEngine
import WebKit

/// Everything you've met (`IdeaLibrary`), shared by every window: gathered from your flashcards and highlights, plus the
/// terms "Explain simply" explained, which it keeps itself in `explained-ideas.json`.
///
/// Costs nothing until there's something to know: without cards, highlights or explained terms no file is read and no page
/// is looked at. The library is built off the main thread and rebuilt only when one of the three changed.
@MainActor
final class KnownIdeas {
    static let shared = KnownIdeas()

    private struct Inputs: Equatable, Sendable {
        var decks = StudyDecksFile()
        var explained = ExplainedIdeas()
        var highlights: [String: PageHighlights] = [:]
    }

    private static let fileName = "explained-ideas.json"
    private var isOn = false
    private var loadedStore: PrivateJSONStore<ExplainedIdeas>?
    /// The decks as read for this, until a window loads the deck store itself.
    private var readDecks: StudyDecksFile?
    private var built: (inputs: Inputs, library: IdeaLibrary)?

    /// The library as last built, for looking an idea up.
    var library: IdeaLibrary { built?.library ?? IdeaLibrary() }

    private var store: PrivateJSONStore<ExplainedIdeas> {
        if let loadedStore { return loadedStore }
        let store = PrivateJSONStore<ExplainedIdeas>(fileName: Self.fileName, empty: ExplainedIdeas())
        loadedStore = store
        return store
    }

    private var hasExplained: Bool {
        loadedStore != nil || FileManager.default.fileExists(atPath: Brand.applicationSupportURL.appendingPathComponent(Self.fileName).path)
    }

    /// Follows the switch. Turning it off takes the marks off open pages and forgets the explained terms.
    func apply(_ on: Bool) {
        guard on != isOn else { return }
        isOn = on
        guard !on else {
            WebProfile.setFeatureMessageHandler(IdeaScripts { webView, message in
                Conveniences.shared.model(for: webView)?.ideaMessage(message, from: webView)
            }, named: IdeaScripts.handlerName, in: IdeaScripts.world)
            return
        }
        WebProfile.setFeatureMessageHandler(nil, named: IdeaScripts.handlerName, in: IdeaScripts.world)
        for model in Conveniences.shared.windows() { model.clearIdeas() }
        if hasExplained { store.change { $0.removeAll() } }
        built = nil
        readDecks = nil
    }

    /// What you know now, for a window's pages.
    func library(for model: BrowserWindowModel) async -> IdeaLibrary {
        var inputs = Inputs()
        if model.isEnabled(.quiz) {
            if let decks = model.studyTools?.decksIfLoaded {
                inputs.decks = decks.file
                readDecks = nil
            } else if let readDecks {
                inputs.decks = readDecks
            } else if StudyDeckStore.exists(at: StudyTools.decksURL) {
                let url = StudyTools.decksURL
                let read = await Task.detached(priority: .utility) { (try? StudyDecksFile.load(from: url)) ?? StudyDecksFile() }.value
                inputs.decks = model.studyTools?.decksIfLoaded?.file ?? read
                readDecks = inputs.decks
            }
        }
        if hasExplained { inputs.explained = store.value }
        if model.isEnabled(.notes), UserDefaults.standard.bool(forKey: BrowserWindowModel.madeHighlightsKey),
           let notes = model.powerTools?.notes {
            inputs.highlights = notes.file.highlights
        }
        if let built, built.inputs == inputs { return built.library }
        let library = await Task.detached(priority: .utility) { [inputs] in
            IdeaLibrary(cards: inputs.decks.decks.values.flatMap { $0 }, explained: inputs.explained.ideas,
                        highlights: Array(inputs.highlights.values))
        }.value
        if isOn { built = (inputs, library) }
        return library
    }

    func remember(_ ideas: [ExplainedIdea]) {
        guard isOn, !ideas.isEmpty else { return }
        store.change { $0.add(ideas) }
    }

    /// Explained terms name the page you were on, so clearing history clears them too.
    func forgetExplained(since: Date?) {
        guard hasExplained else { return }
        store.change { explained in
            if let since { explained.remove { $0.date >= since } } else { explained.removeAll() }
        }
    }

    /// Forgets the terms explained on these pages (removed from History).
    func forgetExplained(at addresses: Set<String>) {
        guard !addresses.isEmpty, hasExplained else { return }
        store.change { explained in
            explained.remove { $0.url.map { addresses.contains($0.absoluteString) } ?? false }
        }
    }

    /// Forgets the terms explained on `sites` and their subdomains ("Clean your soul").
    func forgetExplained(onSites sites: [String]) {
        guard hasExplained else { return }
        store.change { explained in
            explained.remove { idea in
                guard let host = idea.url?.host()?.lowercased() else { return false }
                return sites.contains { host == $0 || host.hasSuffix("." + $0) }
            }
        }
    }

    func flush() { loadedStore?.flush() }
}
