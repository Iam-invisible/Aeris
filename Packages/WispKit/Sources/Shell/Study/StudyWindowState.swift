import BrowserCore
import Foundation
import Observation
import Study

/// What the study tools show in one window: the Study panel (making cards, flashcards, a quiz, review), the
/// Explain simply card, and the lecture panel's live video. Kept in memory only.
@MainActor
@Observable
final class StudyWindowState {
    var equation: String?
    var assignmentID: UUID?
    /// Keep only unsaved documents when leaving the desk. Each Space has its own planner URL.
    var unsavedPapers: [URL: PaperPair] = [:]

    // MARK: Study panel

    enum Screen: Equatable {
        case home, making, flashcards, quiz, review
    }

    var screen: Screen = .home
    /// "Reading part 2 of 3…" while cards are being made.
    var status: String?
    var problem: String?
    /// The page the current cards came from.
    var source: (title: String, url: URL?)?
    var readingSources: [String: CitationSource] = [:]
    var items: [StudyItemDraft] = []
    var questions: [QuizQuestion] = []
    /// Which the panel opens with after making cards; the last one picked.
    var prefersQuiz = false
    @ObservationIgnored var makingTask: Task<Void, Never>?

    // Flashcards
    var cardIndex = 0
    var cardFlipped = false
    /// Fronts saved to the deck from this set (to mark them saved).
    var savedFronts: Set<String> = []

    // Quiz
    var questionIndex = 0
    /// Per question: the verdict and what was picked or typed.
    var answers: [UUID: (verdict: AnswerVerdict, given: String)] = [:]
    var score = QuizScore()

    // Review
    var reviewQueue: [Flashcard] = []
    var reviewFlipped = false
    var reviewedCount = 0

    func resetCards() {
        cardIndex = 0
        cardFlipped = false
        questionIndex = 0
        answers = [:]
        score = QuizScore()
    }

    // MARK: Explain simply

    var explain: ExplainState?
    @ObservationIgnored var explainTask: Task<Void, Never>?

    // MARK: Lecture mode

    var lecture = LectureState()
}

/// The Explain simply card's state.
struct ExplainState: Identifiable {
    let id = UUID()
    let passage: String
    let pageTitle: String?
    var level: ExplainLevel
    /// Where the selection is, in the window's content (top-left origin); nil shows the card at the page's top.
    var anchor: CGRect?
    var result = SimpleExplanation(text: "", terms: [])
    var isWorking = true
    var problem: String?
}

/// The lecture panel's view of the selected tab's video.
struct LectureState {
    /// `LecturePage.key` of the page the state belongs to.
    var page: String?
    var video: LectureVideoState?
    /// The video time when you started typing the note being written.
    var draftStamp: Double?
    var transcript: [TranscriptLine]?
    var transcriptSource: LectureVideo.TranscriptSource?
    var isLoadingTranscript = false
    var transcriptProblem: String?
}
