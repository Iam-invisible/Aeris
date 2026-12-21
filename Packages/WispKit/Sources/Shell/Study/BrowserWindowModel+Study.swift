import AppKit
import Assistant
import BrowserCore
import DesignSystem
import Notes
import Study
import WebKit

/// The study tools in a window: Quiz me and review (the Study panel), Explain simply (a card by the selection),
/// and Lecture mode (the lecture panel). Each checks its switch in Settings ▸ Tools, and the AI ones their
/// assistant mode, before doing anything.
extension BrowserWindowModel {
    /// This window's study state, made the first time a study tool is used.
    var study: StudyWindowState {
        if let state = studyStorage as? StudyWindowState { return state }
        let state = StudyWindowState()
        studyStorage = state
        return state
    }

    /// The study state if a study tool was used in this window (views read this, so they never create it).
    var studyIfMade: StudyWindowState? { studyStorage as? StudyWindowState }

    var studyTools: StudyTools? { powerTools?.study }

    // MARK: Quiz me

    var canQuiz: Bool { isEnabled(.quiz) && assistantMode(.quizzes) != .off && !isPrivate }

    func openStudyPanel() {
        guard isEnabled(.quiz), !isPrivate else { return }
        _ = study
        if sidePanel != .study { withMotion(motion) { sidePanel = .study } }
    }

    /// Quiz Me on This Page: reads the page (or its Reader article) and makes study items from it.
    func quizMe() {
        guard canQuiz, let tab = selectedTab else { return }
        openStudyPanel()
        let state = study
        state.makingTask?.cancel()
        state.problem = nil
        guard assistantIsAvailable else {
            state.screen = .home
            state.problem = AssistantAvailability.status.message ?? "The assistant isn't available right now."
            return
        }
        withMotion(motion) { state.screen = .making }
        state.status = "Reading the page"
        state.makingTask = Task { [weak self, weak state] in
            guard let self, let state else { return }
            guard let page = await self.studyText(for: tab), !self.isProtected(page.url), !self.isProtected(tab.url) else {
                state.screen = .home
                state.problem = "There's no text on this page to quiz you on."
                return
            }
            do {
                state.status = "Writing questions"
                let items = try await QuizMaker.items(for: page) { state.status = $0 }
                guard !Task.isCancelled else { return }
                guard !items.isEmpty else {
                    state.screen = .home
                    state.problem = "The assistant couldn't find anything to quiz you on here."
                    return
                }
                state.readingSources = [:]
                state.source = (page.title, page.url)
                state.items = items
                state.questions = QuizBuilder.quiz(from: items)
                state.savedFronts = []
                state.resetCards()
                withMotion(self.motion) { state.screen = state.prefersQuiz ? .quiz : .flashcards }
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                state.screen = .home
                state.problem = QuizMaker.message(for: error)
            }
            state.status = nil
        }
    }

    func cancelQuizMaking() {
        guard let state = studyIfMade else { return }
        state.makingTask?.cancel()
        state.makingTask = nil
        state.status = nil
        withMotion(motion) { state.screen = .home }
    }

    /// The text to make cards from: Reader's article when Reader is open, otherwise the page.
    private func studyText(for tab: BrowserTab) async -> PageText? {
        if let article = readerArticles[tab.id] {
            let text = HTMLText.plainText(from: article.content)
            if text.count > 200 { return PageText(title: article.title, url: tab.url, text: text) }
        }
        guard selectedTab?.id == tab.id else { return nil }
        return await readSelectedPage()
    }

    /// Saves study items to this Space's deck. Returns how many were new.
    @discardableResult
    func saveToDeck(_ items: [StudyItemDraft]) -> Int {
        guard isEnabled(.quiz), !isPrivate, let tools = studyTools, let state = studyIfMade else { return 0 }
        let cards = items.flatMap { item in
            let source = state.readingSources[item.question]
            return QuizBuilder.flashcards(from: [item], title: source?.title ?? state.source?.title ?? "",
                                          url: source?.url ?? state.source?.url, at: .now)
        }
        let added = tools.decks.add(cards, to: spaceID)
        if added > 0 { ideasChanged() }
        state.savedFronts.formUnion(items.map(\.question))
        let deck = currentSpace?.name ?? "this Space"
        showPageToolNote(added == 0 ? "Already in \(deck)'s cards" : (added == 1 ? "Saved 1 card to \(deck)" : "Saved \(added) cards to \(deck)"))
        return added
    }

    func isSaved(_ item: StudyItemDraft) -> Bool {
        guard let state = studyIfMade else { return false }
        return state.savedFronts.contains(item.question)
            || (studyTools?.decksIfLoaded?.contains(front: item.question, in: spaceID) ?? false)
    }

    /// Records an answer to the current quiz question.
    func answerQuestion(_ question: QuizQuestion, choice: Int? = nil, typed: String? = nil) {
        guard let state = studyIfMade, state.answers[question.id] == nil else { return }
        let verdict: AnswerVerdict
        let given: String
        if let choice, case let .multipleChoice(choices, _) = question.kind {
            verdict = question.check(choice: choice)
            given = choices.indices.contains(choice) ? choices[choice] : ""
        } else {
            given = typed ?? ""
            verdict = question.check(typed: given)
        }
        withMotion(motion) {
            state.answers[question.id] = (verdict, given)
            state.score.record(verdict)
        }
    }

    /// "Count it as right": the typed answer meant the same thing (the check only catches typos).
    func countAsRight(_ question: QuizQuestion) {
        guard let state = studyIfMade, let answered = state.answers[question.id], answered.verdict != .correct else { return }
        withMotion(motion) {
            state.score.countAsRight(answered.verdict)
            state.answers[question.id] = (.correct, answered.given)
        }
    }

    // MARK: Review

    /// Due cards in this Space, for the panel's home and the sidebar.
    var dueCardCount: Int {
        guard isEnabled(.quiz), !isPrivate, let decks = studyTools?.decksIfLoaded else { return 0 }
        return decks.counts(in: spaceID).due
    }

    func startReview() {
        guard isEnabled(.quiz), !isPrivate, let tools = studyTools else { return }
        openStudyPanel()
        let state = study
        state.reviewQueue = tools.decks.due(in: spaceID)
        state.reviewFlipped = false
        state.reviewedCount = 0
        withMotion(motion) { state.screen = .review }
    }

    /// Grades the card in front and shows the next; a forgotten card comes back at the end of this sitting.
    func grade(_ grade: ReviewGrade) {
        guard let tools = studyTools, let state = studyIfMade, let card = state.reviewQueue.first else { return }
        tools.decks.review(card.id, grade: grade, in: spaceID)
        withMotion(motion) {
            state.reviewQueue.removeFirst()
            if grade == .again, let updated = tools.decks.cards(in: spaceID).first(where: { $0.id == card.id }) {
                state.reviewQueue.append(updated)
            }
            state.reviewedCount += 1
            state.reviewFlipped = false
        }
    }

    // MARK: Explain simply

    var canExplain: Bool { isEnabled(.explainSimply) && assistantMode(.explainSimply) != .off }

    /// Explain Simply on the page's selection: a card next to it with the passage in plainer words.
    /// - Parameter clicked: the web view that was right-clicked (a split pane or Peek), else the selected tab's.
    func explainSelection(in clicked: WKWebView? = nil) {
        guard canExplain, let webView = clicked ?? selectedTab.flatMap({ liveWebView(for: $0.id) }) else { return }
        Task {
            guard !isProtected(webView.url), let selection = await SelectionReader.read(webView), !isProtected(webView.url), let passage = ExplainSelection.clean(selection.text) else {
                showPageToolNote("Select a sentence or two on the page first.")
                return
            }
            explain(passage, pageTitle: webView.title, anchor: SelectionReader.windowRect(of: selection.rect, in: webView))
        }
    }

    func explain(_ passage: String, pageTitle: String?, anchor: CGRect?, level: ExplainLevel = .simple) {
        guard canExplain else { return }
        let state = study
        explainTask?.cancel()
        var card = ExplainState(passage: passage, pageTitle: pageTitle, level: level, anchor: anchor)
        guard assistantIsAvailable else {
            card.isWorking = false
            card.problem = AssistantAvailability.status.message ?? "The assistant isn't available right now."
            withMotion(motion) { state.explain = card }
            return
        }
        withMotion(motion) { state.explain = card }
        let id = card.id
        explainTask = Task { [weak self, weak state] in
            do {
                let result = try await Explainer.explain(passage, level: level, pageTitle: pageTitle) { partial in
                    guard state?.explain?.id == id else { return }
                    state?.explain?.result = partial
                }
                guard state?.explain?.id == id else { return }
                state?.explain?.result = result
                self?.rememberExplained(result.terms, pageTitle: pageTitle)
            } catch is CancellationError {
            } catch {
                guard state?.explain?.id == id else { return }
                state?.explain?.problem = Explainer.message(for: error)
            }
            if state?.explain?.id == id { state?.explain?.isWorking = false }
        }
    }

    /// "Simpler": the same passage, one step plainer, in the same place.
    func explainSimpler() {
        guard let card = studyIfMade?.explain, let next = card.level.next else { return }
        explain(card.passage, pageTitle: card.pageTitle, anchor: card.anchor, level: next)
    }

    func closeExplanation() {
        explainTask?.cancel()
        guard let state = studyIfMade, state.explain != nil else { return }
        withMotion(motion) { state.explain = nil }
    }

    /// Kept with the window's study state so a new explanation stops the last one.
    private var explainTask: Task<Void, Never>? {
        get { studyIfMade?.explainTask }
        set { study.explainTask = newValue }
    }

    // MARK: Lecture mode

    var canTakeLectureNotes: Bool {
        isEnabled(.lectureMode) && !isPrivate && selectedTab?.url.flatMap(LecturePage.key(for:)) != nil
    }

    func toggleLectureNotes() {
        guard isEnabled(.lectureMode), !isPrivate else { return }
        _ = study
        withMotion(motion) { sidePanel = sidePanel == .lecture ? nil : .lecture }
    }

    /// Reads the video's time and speed (the lecture panel asks twice a second while it's open).
    func refreshLecture() async {
        guard let state = studyIfMade, let tab = selectedTab, let url = tab.url, let page = LecturePage.key(for: url),
              let webView = liveWebView(for: tab.id) else {
            studyIfMade?.lecture = LectureState()
            return
        }
        if state.lecture.page != page { state.lecture = LectureState(page: page) }
        var video = await LectureVideo.state(in: webView)
        guard state.lecture.page == page else { return }
        // During a YouTube ad the player reports the ad's time; keep the lecture's, so notes aren't stamped with it.
        if var shown = video, shown.isAd {
            shown.time = state.lecture.video?.time ?? 0
            shown.duration = state.lecture.video?.duration ?? 0
            video = shown
        }
        if state.lecture.video != video { state.lecture.video = video }
    }

    /// The video time a note started at: when you began typing it.
    func beginLectureNote() {
        guard let state = studyIfMade, state.lecture.draftStamp == nil else { return }
        state.lecture.draftStamp = state.lecture.video?.time ?? 0
    }

    func addLectureNote(_ text: String) {
        guard isEnabled(.lectureMode), !isPrivate, let tools = powerTools, let state = studyIfMade,
              let tab = selectedTab, let url = tab.url, let page = LecturePage.key(for: url) else { return }
        let stamp = state.lecture.draftStamp ?? state.lecture.video?.time ?? 0
        let title = state.lecture.video?.title ?? tab.title
        tools.notes.changeLecture(page, title: title, url: url) { $0.add(text, at: stamp, on: .now) }
        state.lecture.draftStamp = nil
    }

    func seekLecture(to seconds: Double) {
        guard let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        Task {
            if await LectureVideo.seek(to: seconds, in: webView) {
                await refreshLecture()
            } else {
                showPageToolNote("There's no video on this page.")
            }
        }
    }

    /// Sets the video's speed and remembers it for the site.
    func setLectureSpeed(_ rate: Double) {
        guard let tab = selectedTab, let url = tab.url, let webView = liveWebView(for: tab.id) else { return }
        Task {
            guard await LectureVideo.setRate(rate, in: webView) else { return }
            if let site = PlaybackSpeed.site(for: url) { studyTools?.rememberSpeed(rate, for: site) }
            await refreshLecture()
        }
    }

    func loadTranscript() {
        guard let state = studyIfMade, let tab = selectedTab, let webView = liveWebView(for: tab.id),
              !state.lecture.isLoadingTranscript else { return }
        let page = state.lecture.page
        state.lecture.isLoadingTranscript = true
        state.lecture.transcriptProblem = nil
        Task {
            let found = await LectureVideo.transcript(in: webView)
            guard state.lecture.page == page else { return }
            state.lecture.isLoadingTranscript = false
            if let found {
                state.lecture.transcript = found.lines
                state.lecture.transcriptSource = found.source
            } else {
                state.lecture.transcriptProblem = "This video doesn't have a transcript \(Brand.name) can read."
            }
        }
    }

    /// Opens a video's notes from Notes: goes to the video, and to a moment if one was clicked.
    func openLecture(_ notes: LectureNotes, at seconds: Double? = nil) {
        let target = seconds.map { LecturePage.link(notes.url, at: $0) } ?? notes.url
        if let tab = selectedTab, let url = tab.url, LecturePage.key(for: url) == notes.page {
            if let seconds { seekLecture(to: seconds) }
            return
        }
        open(target)
    }
}
