import BrowserCore
import DesignSystem
import Study
import SwiftUI

/// The Study panel beside the page: make flashcards or a quiz from the page, then review saved cards when
/// they're due. Cards are kept per Space.
struct StudyPanel: View {
    let model: BrowserWindowModel
    let study: StudyTools

    var body: some View {
        let state = model.study
        VStack(alignment: .leading, spacing: 10) {
            if let problem = state.problem, state.screen == .home {
                Label(problem, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            switch state.screen {
            case .home: StudyHome(model: model, study: study, state: state)
            case .making: making(state)
            case .flashcards: FlashcardsView(model: model, state: state)
            case .quiz: QuizView(model: model, state: state)
            case .review: ReviewView(model: model, state: state)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func making(_ state: StudyWindowState) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            WispThinking(state.status ?? "Reading the page")
            Text("Questions come from Apple Intelligence on your Mac. Check anything that looks off against the page.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Cancel") { model.cancelQuizMaking() }
                .buttonStyle(.wispText)
        }
        .padding(.top, 6)
    }
}

/// Where the panel starts: quiz me on this page, and this Space's deck.
private struct StudyHome: View {
    let model: BrowserWindowModel
    let study: StudyTools
    let state: StudyWindowState

    var body: some View {
        let counts = study.decks.counts(in: model.spaceID)
        VStack(alignment: .leading, spacing: 10) {
            WispIconView(.spark, size: 22).foregroundStyle(.tint).padding(.top, 4)
            Text(model.canQuiz ? "Turn this page into flashcards or a short quiz. Save the cards you want to keep, and they come back when it's time to review."
                 : "Review the cards you saved in this Space when they're due.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.canQuiz {
                StudyRow(title: "Flashcards from this page", systemImage: "rectangle.on.rectangle.angled") {
                    state.prefersQuiz = false
                    model.quizMe()
                }
                StudyRow(title: "Quiz me on this page", systemImage: "checklist") {
                    state.prefersQuiz = true
                    model.quizMe()
                }
                if !state.items.isEmpty {
                    StudyRow(title: "Back to the last cards", systemImage: "arrow.uturn.backward") {
                        withMotion(model.motion) { state.screen = state.prefersQuiz ? .quiz : .flashcards }
                    }
                }
            }
            WispDivider().padding(.vertical, 4)
            Text("\(model.currentSpace?.name ?? "This Space")'s cards").font(.system(size: 12, weight: .semibold))
            if counts.total == 0 {
                Text("No saved cards yet.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(deckLine(counts)).font(.caption).foregroundStyle(.secondary)
                if counts.due > 0 {
                    Button(counts.due == 1 ? "Review 1 card" : "Review \(counts.due) cards") { model.startReview() }
                        .buttonStyle(.wispPill)
                } else if let next = study.decks.file.nextDue(in: model.spaceID) {
                    Text("Next review \(next.formatted(.relative(presentation: .named))).")
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }
            if let problem = study.decks.problem {
                Label(problem, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
    }

    private func deckLine(_ counts: DeckCounts) -> String {
        let cards = counts.total == 1 ? "1 card" : "\(counts.total) cards"
        return counts.due > 0 ? "\(cards), \(counts.due) due now" : "\(cards), all caught up"
    }
}

/// One card at a time: click to turn it over, arrows to move, and save the ones worth keeping.
private struct FlashcardsView: View {
    let model: BrowserWindowModel
    let state: StudyWindowState

    var body: some View {
        let items = state.items
        let index = min(state.cardIndex, max(items.count - 1, 0))
        VStack(alignment: .leading, spacing: 10) {
            StudyHeader(model: model, state: state, title: "Card \(index + 1) of \(items.count)")
            if items.indices.contains(index) {
                let item = items[index]
                CardFace(front: item.question, back: item.answer, detail: item.explanation, flipped: state.cardFlipped)
                    .onTapGesture { withMotion(model.motion) { state.cardFlipped.toggle() } }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(state.cardFlipped ? "Shows the question" : "Shows the answer")
                HStack {
                    IconButton("chevron.left", help: "Previous card", size: 26, isEnabled: index > 0) { move(-1) }
                    IconButton("chevron.right", help: "Next card", size: 26, isEnabled: index < items.count - 1) { move(1) }
                    Spacer()
                    let saved = model.isSaved(item)
                    Button(saved ? "Saved" : "Save card", systemImage: saved ? "checkmark" : "plus") { model.saveToDeck([item]) }
                        .buttonStyle(.wispText)
                        .disabled(saved)
                }
            }
            Button("Save all \(items.count) cards") { model.saveToDeck(items) }
                .buttonStyle(.wispPill)
                .disabled(items.allSatisfy(model.isSaved))
            Spacer(minLength: 0)
        }
        .background { keyboardShortcuts }
    }

    private func move(_ step: Int) {
        withMotion(model.motion) {
            state.cardIndex = min(max(state.cardIndex + step, 0), max(state.items.count - 1, 0))
            state.cardFlipped = false
        }
    }

    /// Space turns the card; the arrow keys move.
    private var keyboardShortcuts: some View {
        Group {
            Button("") { move(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { move(1) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

/// A quiz: pick or type an answer, see why, and a score at the end.
private struct QuizView: View {
    let model: BrowserWindowModel
    let state: StudyWindowState
    @State private var typed = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let questions = state.questions
        VStack(alignment: .leading, spacing: 10) {
            if state.questionIndex >= questions.count {
                StudyHeader(model: model, state: state, title: "Done")
                finished
            } else {
                let question = questions[state.questionIndex]
                StudyHeader(model: model, state: state, title: "Question \(state.questionIndex + 1) of \(questions.count)")
                Text(question.prompt)
                    .font(.system(size: 14, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                answer(question)
                if let answered = state.answers[question.id] {
                    feedback(question, verdict: answered.verdict)
                    Button(state.questionIndex + 1 < questions.count ? "Next question" : "See my score") {
                        typed = ""
                        withMotion(model.motion) { state.questionIndex += 1 }
                    }
                    .buttonStyle(.wispPill)
                    .keyboardShortcut(.defaultAction)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func answer(_ question: QuizQuestion) -> some View {
        let answered = state.answers[question.id]
        switch question.kind {
        case let .multipleChoice(choices, right):
            VStack(spacing: 6) {
                ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                    ChoiceButton(text: choice, state: choiceState(index, right: right, picked: answered?.given == choice,
                                                                  answered: answered != nil)) {
                        model.answerQuestion(question, choice: index)
                    }
                    .disabled(answered != nil)
                }
            }
        case .shortAnswer:
            HStack(spacing: 6) {
                TextField("Your answer", text: $typed)
                    .focused($fieldFocused)
                    .wispField(isFocused: fieldFocused)
                    .disabled(answered != nil)
                    .onSubmit { check(question) }
                if answered == nil {
                    Button("Check") { check(question) }
                        .buttonStyle(.wispText)
                        .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { fieldFocused = true }
        }
    }

    private func check(_ question: QuizQuestion) {
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.answerQuestion(question, typed: typed)
    }

    private func choiceState(_ index: Int, right: Int, picked: Bool, answered: Bool) -> ChoiceButton.Look {
        guard answered else { return .plain }
        if index == right { return .right }
        return picked ? .wrong : .faded
    }

    private func feedback(_ question: QuizQuestion, verdict: AnswerVerdict) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(verdict.title, systemImage: verdict == .correct ? "checkmark.circle.fill"
                  : (verdict == .close ? "circle.lefthalf.filled" : "xmark.circle"))
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(verdict == .correct ? Color.green : (verdict == .close ? Color.orange : Color.secondary))
            // A right pick is already lit in the list; a typed answer shows the expected wording.
            if verdict != .correct || !question.isMultipleChoice {
                Text("Answer: \(question.answerText)").font(.system(size: 12.5))
            }
            // The check catches typos, not synonyms; you know whether "sugars" meant "carbohydrates".
            if verdict != .correct, !question.isMultipleChoice {
                Button("Count it as right") { model.countAsRight(question) }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
            }
            if !question.explanation.isEmpty {
                Text(question.explanation).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.045)))
        .transition(.opacity)
    }

    private var finished: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.score.summary).wispTitleFont(22)
            Text(state.score.cheer).font(.system(size: 13)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            let missed = state.items.filter { item in
                guard let question = state.questions.first(where: { $0.prompt == item.question }) else { return false }
                return state.answers[question.id]?.verdict != .correct
            }
            if !missed.isEmpty {
                Button(missed.count == 1 ? "Save the 1 I missed" : "Save the \(missed.count) I missed") { model.saveToDeck(missed) }
                    .buttonStyle(.wispPill)
                    .disabled(missed.allSatisfy(model.isSaved))
            }
            Button("Save all \(state.items.count) cards") { model.saveToDeck(state.items) }
                .buttonStyle(.wispText)
                .disabled(state.items.allSatisfy(model.isSaved))
            Button("Try again") {
                withMotion(model.motion) {
                    state.questions = QuizBuilder.quiz(from: state.items)
                    state.resetCards()
                }
            }
            .buttonStyle(.wispText)
        }
    }
}

/// Saved cards that are due: think of the answer, turn the card, then say how well you knew it.
private struct ReviewView: View {
    let model: BrowserWindowModel
    let state: StudyWindowState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StudyHeader(model: model, state: state, title: state.reviewQueue.isEmpty ? "Review" : "\(state.reviewQueue.count) to go")
            if let card = state.reviewQueue.first {
                CardFace(front: card.front, back: card.back, detail: card.sourceTitle.isEmpty ? "" : "From \(card.sourceTitle)",
                         flipped: state.reviewFlipped)
                    .onTapGesture { withMotion(model.motion) { state.reviewFlipped = true } }
                if state.reviewFlipped {
                    HStack(spacing: 6) {
                        ForEach(ReviewGrade.allCases) { grade in
                            GradeButton(grade: grade, preview: card.schedule.preview(grade, at: .now)) { model.grade(grade) }
                        }
                    }
                } else {
                    Button("Show answer") { withMotion(model.motion) { state.reviewFlipped = true } }
                        .buttonStyle(.wispPill)
                        .keyboardShortcut(.space, modifiers: [])
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state.reviewedCount == 0 ? "Nothing to review" : "All caught up").wispTitleFont(22)
                    Text(state.reviewedCount == 1 ? "You reviewed 1 card." : (state.reviewedCount > 1 ? "You reviewed \(state.reviewedCount) cards." : "No cards are due in this Space."))
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                    if let next = model.studyTools?.decks.file.nextDue(in: model.spaceID) {
                        Text("Next review \(next.formatted(.relative(presentation: .named))).")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// "Card 2 of 6" with a way back to the panel's start.
private struct StudyHeader: View {
    let model: BrowserWindowModel
    let state: StudyWindowState
    let title: String

    var body: some View {
        HStack(spacing: 6) {
            IconButton("chevron.backward", help: "Back", size: 22) {
                withMotion(model.motion) { state.screen = .home }
            }
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            Spacer()
            if state.screen == .flashcards || state.screen == .quiz {
                WispSegmentedPicker(selection: Binding(get: { state.screen }, set: { screen in
                    state.prefersQuiz = screen == .quiz
                    withMotion(model.motion) { state.screen = screen }
                }), options: [.flashcards, .quiz]) { $0 == .quiz ? "Quiz" : "Cards" }
                .frame(width: 120)
            }
        }
    }
}

/// A flashcard: the question, or the answer once turned over.
private struct CardFace: View {
    let front: String
    let back: String
    let detail: String
    let flipped: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(flipped ? "Answer" : "Question")
                .font(.system(size: 10.5, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(.tertiary)
            Text(flipped ? back : front)
                .font(.system(size: flipped ? 15 : 14, weight: flipped ? .semibold : .regular))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if flipped, !detail.isEmpty {
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !flipped {
                Text("Click to turn over").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(flipped ? 0.07 : 0.045)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        .contentShape(Rectangle())
        .id(flipped)
        .transition(.opacity)
    }
}

/// A multiple-choice answer, lit green when right and muted when wrong after answering.
private struct ChoiceButton: View {
    enum Look { case plain, right, wrong, faded }
    let text: String
    let state: Look
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(text).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if state == .right { Image(systemName: "checkmark").foregroundStyle(.green) }
                if state == .wrong { Image(systemName: "xmark").foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(state == .right ? Color.green.opacity(0.6) : Color.primary.opacity(0.06)))
            .opacity(state == .faded ? 0.55 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var fill: Color {
        switch state {
        case .right: Color.green.opacity(0.12)
        case .wrong: Color.primary.opacity(0.08)
        default: Color.primary.opacity(hovering ? 0.08 : 0.045)
        }
    }
}

/// Again / Hard / Good / Easy, each with when the card would come back.
private struct GradeButton: View {
    let grade: ReviewGrade
    let preview: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(grade.title).font(.system(size: 12, weight: .semibold))
                Text(preview).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(grade == .good ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(Color.primary.opacity(0.06))))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character(String(ReviewGrade.allCases.firstIndex(of: grade)! + 1))), modifiers: [])
        .wispHelp("\(grade.title): back in \(preview)")
    }
}

/// A starting point in a study panel: a soft card row, firmer under the pointer.
struct StudyRow: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 18)
                Text(title).font(.system(size: 12.5, weight: .medium))
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(hovering ? 0.08 : 0.045)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
