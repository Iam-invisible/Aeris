import Foundation
import Testing
@testable import BrowserCore

/// Which ideas Wisp says you've met, and which it calls new on a page.
@Suite struct IdeasTests {
    private let day = Date(timeIntervalSince1970: 1_760_000_000)

    private func card(_ front: String, _ back: String) -> Flashcard {
        Flashcard(front: front, back: back, sourceTitle: "Cells", created: day)
    }

    @Test(arguments: [
        ("What does “osmosis” mean?", "Water moving through a membrane from low to high concentration", ["osmosis"]),
        ("What is the Calvin cycle?", "The part of photosynthesis that makes sugar", ["Calvin cycle"]),
        ("Which organelle makes most of a cell's ATP?", "The mitochondria", ["mitochondria"]),
        ("Photosynthesis", "How plants make food from light", ["Photosynthesis"]),
        ("Define natural selection", "Better adapted organisms survive more", ["natural selection"]),
        ("Is a virus alive?", "No", []),
        ("How many chromosomes do humans have?", "46", []),
        ("What do plants take in through their roots?", "Water", []),
    ])
    func cardsNameTheirIdeas(front: String, back: String, expected: [String]) {
        #expect(IdeaTerm.terms(front: front, back: back) == expected)
    }

    @Test func spellingsOfOneIdeaShareAKey() {
        #expect(IdeaTerm.key("The Cell Membranes") == IdeaTerm.key("cell membrane"))
        #expect(IdeaTerm.key("Théories") == IdeaTerm.key("theory"))
        // Words that only look plural stay whole.
        for word in ["osmosis", "virus", "class", "gas"] { #expect(IdeaTerm.key(word) == word) }
    }

    @Test func everydayWordsAndSentencesAreNotIdeas() {
        for text in ["water", "the", "2024", "of the", "cat", "one two three four five six seven", "", "Read more"] {
            #expect(!IdeaTerm.isWorthMarking(text), "\(text)")
        }
        for text in ["DNA", "entropy", "cell wall", "Nile"] { #expect(IdeaTerm.isWorthMarking(text), "\(text)") }
    }

    @Test func libraryGathersEverythingAboutAnIdea() throws {
        let page = PageHighlights(page: "a", url: URL(string: "https://a.example/x")!, title: "Plants", highlights: [
            Highlight(quote: TextQuote(exact: "Without osmosis, roots could not take up water.", prefix: "", suffix: ""),
                      created: day.addingTimeInterval(200)),
            Highlight(quote: TextQuote(exact: "turgor pressure", prefix: "", suffix: ""), created: day),
        ], modified: day)
        let library = IdeaLibrary(
            cards: [card("What does “osmosis” mean?", "Water crossing a membrane")],
            explained: [ExplainedIdea(term: "Osmosis", meaning: "Water moving to balance salt", title: "Salt", url: nil,
                                      date: day.addingTimeInterval(100))],
            highlights: [page])
        #expect(Set(library.ideas.keys) == ["osmosis", "turgor pressure"])
        let osmosis = try #require(library.ideas["osmosis"])
        #expect(osmosis.sources.map(\.title) == ["Plants", "Salt", "Cells"]) // newest first
        #expect(osmosis.firstMet == day)
    }

    @Test func aCardWhoseAnswerIsTheIdeaShowsItsQuestion() {
        let library = IdeaLibrary(cards: [card("Which organelle makes ATP?", "Mitochondria")])
        #expect(library.ideas["mitochondria"]?.sources.first?.text == "Which organelle makes ATP?")
    }

    @Test func onlyLearnedCardsAreDueForReview() {
        var learned = card("Photosynthesis", "Food from light")
        let new = IdeaLibrary(cards: [learned]).ideas["photosynthesis"]?.sources.first
        #expect(new?.isDueForReview(at: day.addingTimeInterval(1e7)) == false)
        learned.schedule = learned.schedule.reviewed(.good, at: day)
        let source = IdeaLibrary(cards: [learned]).ideas["photosynthesis"]?.sources.first
        #expect(source?.isDueForReview(at: day.addingTimeInterval(60)) == false)
        #expect(source?.isDueForReview(at: day.addingTimeInterval(1e7)) == true)
    }

    @Test func explainedTermsAreKeptOnceAndCapped() {
        var explained = ExplainedIdeas()
        func idea(_ term: String, _ meaning: String) -> ExplainedIdea {
            ExplainedIdea(term: term, meaning: meaning, title: "", url: nil, date: day)
        }
        explained.add([idea("entropy", "old"), idea("water", "everyday")])
        explained.add([idea("Entropy", "new")])
        #expect(explained.ideas.map(\.meaning) == ["new"])
        explained.add((0..<1_100).map { idea("concept number \($0)", "x") })
        #expect(explained.ideas.count == ExplainedIdeas.maximum && explained.ideas.last?.term == "concept number 1099")
    }

    @Test func newIdeasAreThePagesMainOnesYouHaveNotMet() {
        func candidate(_ text: String, _ count: Int, marked: Bool = false) -> IdeaCandidate {
            IdeaCandidate(text: text, key: IdeaTerm.key(text), count: count, isMarked: marked)
        }
        let page = PageIdeas(known: ["photosynthesis", "cell membrane"], candidates: [
            candidate("photosynthesis", 20, marked: true), candidate("membrane", 8), candidate("thylakoid", 3),
            candidate("Robert Hill", 1), candidate("chlorophyll", 9, marked: true), candidate("Help", 4),
        ])
        #expect(page.fresh.map(\.text) == ["thylakoid", "chlorophyll"]) // page order
        #expect(page.isWorthOffering)
        #expect(page.summary == "2 ideas you've met, 2 new")
        #expect(!PageIdeas(known: ["photosynthesis"], candidates: [candidate("thylakoid", 3)]).isWorthOffering)
        let many = PageIdeas(known: [], candidates: (0..<20).map { candidate("concept\($0)", 5) })
        #expect(many.fresh.count == PageIdeas.maximumFresh && !many.isWorthOffering)
    }
}
