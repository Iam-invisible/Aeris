import Foundation
import Testing
@testable import BrowserCore

private let now = Date(timeIntervalSince1970: 1_800_000_000) // a Friday, 08:00 UTC
private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 2 // Monday
    return calendar
}

/// A fixed "random" order for shuffled choices.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

@Suite("Spaced repetition")
struct SpacedRepetitionTests {
    @Test func newCardsAreDueAtOnce() {
        let card = Flashcard(front: "Q", back: "A", created: now)
        #expect(card.schedule.isDue(at: now))
        #expect(card.schedule.isNew)
    }

    @Test func goodAnswersGrowTheGap() {
        var schedule = CardSchedule(due: now)
        schedule = schedule.reviewed(.good, at: now, calendar: utc)
        #expect(schedule.intervalDays == 1)
        schedule = schedule.reviewed(.good, at: now, calendar: utc)
        #expect(schedule.intervalDays == 6)
        schedule = schedule.reviewed(.good, at: now, calendar: utc)
        #expect(schedule.intervalDays == 15) // 6 × 2.5
        #expect(schedule.repetitions == 3)
        #expect(schedule.due == utc.date(byAdding: .day, value: 15, to: now))
        #expect(abs(schedule.ease - 2.5) < 0.0001) // "Good" (quality 4) keeps the ease
    }

    @Test func easyJumpsAheadAndHardGrowsSlowly() {
        let first = CardSchedule(due: now).reviewed(.easy, at: now, calendar: utc)
        #expect(first.intervalDays == 4)
        #expect(first.ease > 2.5)
        // A new card: Again 10 min, Hard an hour (still new), Good a day, Easy 4 days.
        let new = CardSchedule(due: now)
        #expect([ReviewGrade.again, .hard, .good, .easy].map { new.preview($0, at: now, calendar: utc) } == ["10 min", "1 h", "1 day", "4 days"])
        #expect(new.reviewed(.hard, at: now, calendar: utc).repetitions == 0)
        var hard = CardSchedule(due: now).reviewed(.good, at: now, calendar: utc).reviewed(.good, at: now, calendar: utc)
        hard = hard.reviewed(.hard, at: now, calendar: utc)
        #expect(hard.intervalDays == 7) // 6 × 1.2, and always at least a day longer
        #expect(hard.ease < 2.5)
    }

    @Test func forgettingStartsOverSoonAndMakesItHarder() {
        var schedule = CardSchedule(due: now).reviewed(.good, at: now, calendar: utc).reviewed(.good, at: now, calendar: utc)
        schedule = schedule.reviewed(.again, at: now, calendar: utc)
        #expect(schedule.repetitions == 0)
        #expect(schedule.lapses == 1)
        #expect(schedule.intervalDays == 0)
        #expect(schedule.due == now.addingTimeInterval(600))
        #expect(abs(schedule.ease - 2.3) < 0.0001)
        // Forgetting a new card isn't a lapse.
        #expect(CardSchedule(due: now).reviewed(.again, at: now).lapses == 0)
    }

    @Test func easeNeverFallsBelowTheFloor() {
        var schedule = CardSchedule(due: now)
        for _ in 0..<20 { schedule = schedule.reviewed(.again, at: now) }
        #expect(schedule.ease == CardSchedule.minimumEase)
    }

    @Test func gapsStopAtAYear() {
        var schedule = CardSchedule(due: now)
        for _ in 0..<20 { schedule = schedule.reviewed(.easy, at: now, calendar: utc) }
        #expect(schedule.intervalDays == CardSchedule.maximumIntervalDays)
    }

    @Test func previewsReadLikeAnki() {
        let schedule = CardSchedule(due: now)
        #expect(schedule.preview(.again, at: now, calendar: utc) == "10 min")
        #expect(schedule.preview(.good, at: now, calendar: utc) == "1 day")
        #expect(schedule.preview(.easy, at: now, calendar: utc) == "4 days")
        #expect(CardSchedule.gapText(86_400 * 62) == "2 mo")
        #expect(CardSchedule.gapText(86_400 * 365) == "1 yr")
    }
}

@Suite("Study decks")
struct StudyDeckTests {
    let biology = UUID(), history = UUID()

    @Test func eachSpaceHasItsOwnDeckWithoutDuplicates() {
        var file = StudyDecksFile()
        let added = file.add([Flashcard(front: "What is ATP?", back: "Energy", created: now),
                              Flashcard(front: "what is ATP", back: "Again", created: now),
                              Flashcard(front: "  ", back: "Empty", created: now),
                              Flashcard(front: "Mitosis", back: "", created: now)], to: biology)
        #expect(added == 1)
        file.add([Flashcard(front: "What is ATP?", back: "Other deck", created: now)], to: history)
        #expect(file.cards(in: biology).count == 1)
        #expect(file.cards(in: history).count == 1)
        #expect(file.contains(front: "WHAT IS ATP?!", in: biology))
    }

    @Test func dueCardsSeenOnesFirstThenNew() {
        var file = StudyDecksFile()
        let seen = Flashcard(front: "Seen", back: "1", created: now.addingTimeInterval(-100))
        let new = Flashcard(front: "New", back: "2", created: now.addingTimeInterval(-200))
        file.add([new, seen], to: biology)
        file.review(seen.id, grade: .again, in: biology, at: now.addingTimeInterval(-1_000), calendar: utc)
        let due = file.due(in: biology, at: now)
        #expect(due.map(\.front) == ["Seen", "New"])
        #expect(file.counts(in: biology, at: now) == DeckCounts(total: 2, due: 2, new: 1))
    }

    @Test func reviewingMovesTheCardOutOfToday() {
        var file = StudyDecksFile()
        let card = Flashcard(front: "Q", back: "A", created: now)
        file.add([card], to: biology)
        file.review(card.id, grade: .good, in: biology, at: now, calendar: utc)
        #expect(file.due(in: biology, at: now).isEmpty)
        #expect(file.nextDue(in: biology) == utc.date(byAdding: .day, value: 1, to: now))
        file.remove(card.id, from: biology)
        #expect(file.decks.isEmpty)
    }

    @Test func savesPrivatelyAndReadsBack() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = folder.appendingPathComponent("decks.json")
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try StudyDecksFile.load(from: url) == StudyDecksFile())
        var file = StudyDecksFile()
        file.add([Flashcard(front: "Q", back: "A", sourceTitle: "Cells", sourceURL: URL(string: "https://example.com"), created: now)],
                 to: biology)
        try file.save(to: url)
        #expect(try StudyDecksFile.load(from: url) == file)
        let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }

    @Test func oldFilesWithMissingFieldsStillLoad() throws {
        let json = #"{"decks":{"\#(biology.uuidString)":[{"front":"Q","back":"A"}]}}"#
        let file = try JSONDecoder().decode(StudyDecksFile.self, from: Data(json.utf8))
        #expect(file.cards(in: biology).first?.back == "A")
        #expect(file.cards(in: biology).first?.schedule.isNew == true)
    }
}

@Suite("Quiz building")
struct QuizBuilderTests {
    @Test func cleansWhatTheModelWrote() {
        let items = QuizBuilder.clean([
            StudyItemDraft(question: "Q: What do  plants make\nin photosynthesis?", answer: "A: Glucose",
                           wrongAnswers: ["Protein", "glucose", "", "Salt", "Protein", "Fat"], explanation: " Sugar made from light. "),
            StudyItemDraft(question: "what do plants make in photosynthesis", answer: "Sugar"), // repeat
            StudyItemDraft(question: "", answer: "Nothing"),
            StudyItemDraft(question: "Chlorophyll is green. What color is it?", answer: "Chlorophyll"), // gives it away
            StudyItemDraft(question: "• “Where does it happen?”", answer: "In chloroplasts"),
        ])
        #expect(items.count == 2)
        #expect(items[0].question == "What do plants make in photosynthesis?")
        #expect(items[0].answer == "Glucose")
        #expect(items[0].wrongAnswers == ["Protein", "Salt", "Fat"])
        #expect(items[0].explanation == "Sugar made from light.")
        #expect(items[1].question == "Where does it happen?")
    }

    @Test func capsTheCount() {
        let drafts = (1...20).map { StudyItemDraft(question: "Question \($0)?", answer: "Answer \($0)") }
        #expect(QuizBuilder.clean(drafts).count == QuizBuilder.maxItems)
    }

    @Test func mixesMultipleChoiceAndShortAnswer() {
        let items = (1...6).map { StudyItemDraft(question: "Q\($0)?", answer: "Answer \($0)", wrongAnswers: ["W1", "W2", "W3"]) }
            + [StudyItemDraft(question: "No options?", answer: "Short")]
        var generator = SeededGenerator(state: 42)
        let quiz = QuizBuilder.quiz(from: items, using: &generator)
        #expect(quiz.count == 7)
        for (index, question) in quiz.enumerated() {
            switch question.kind {
            case let .multipleChoice(choices, answer):
                #expect(index % 3 != 2)
                #expect(choices.count == 4)
                #expect(choices[answer] == items[index].answer)
                #expect(question.check(choice: answer) == .correct)
                #expect(question.check(choice: (answer + 1) % 4) == .incorrect)
            case let .shortAnswer(answer):
                #expect(index % 3 == 2 || index == 6)
                #expect(answer == items[index].answer)
            }
        }
    }

    @Test func flashcardsKeepTheirSource() {
        let cards = QuizBuilder.flashcards(from: [StudyItemDraft(question: "Q?", answer: "A")], title: "Cells",
                                           url: URL(string: "https://bio.test/cells"), at: now)
        #expect(cards.first?.front == "Q?")
        #expect(cards.first?.back == "A")
        #expect(cards.first?.sourceTitle == "Cells")
    }
}

@Suite("Answer checking")
struct AnswerCheckTests {
    @Test func forgivesCaseAccentsPunctuationAndArticles() {
        #expect(AnswerCheck.verdict("the Mitochondria.", expected: "Mitochondria") == .correct)
        #expect(AnswerCheck.verdict("Éclair", expected: "eclair") == .correct)
        #expect(AnswerCheck.verdict("a chloroplast", expected: "Chloroplast") == .correct)
    }

    @Test func forgivesSmallTypos() {
        #expect(AnswerCheck.verdict("photosynthsis", expected: "Photosynthesis") == .correct)
        #expect(AnswerCheck.verdict("photo", expected: "Photosynthesis") == .incorrect)
        #expect(AnswerCheck.verdict("cat", expected: "car") == .incorrect) // short words must match
    }

    @Test func keyWordsInAnyOrder() {
        #expect(AnswerCheck.verdict("energy and sunlight", expected: "Sunlight and energy") == .correct)
        #expect(AnswerCheck.verdict("sunlight", expected: "Sunlight, water and carbon dioxide") == .incorrect)
        #expect(AnswerCheck.verdict("sunlight and water", expected: "Sunlight, water and carbon dioxide") == .close)
    }

    @Test func emptyIsWrong() {
        #expect(AnswerCheck.verdict("  ", expected: "Paris") == .incorrect)
        #expect(AnswerCheck.verdict("London", expected: "Paris") == .incorrect)
    }

    @Test func scoreSummaries() {
        var score = QuizScore()
        score.record(.correct)
        score.record(.close)
        score.record(.incorrect)
        #expect(score.summary == "1 of 3 right, 1 almost")
        #expect(!score.cheer.isEmpty)
        var overruled = QuizScore()
        overruled.record(.incorrect)
        overruled.record(.close)
        overruled.countAsRight(.incorrect)
        overruled.countAsRight(.close)
        overruled.countAsRight(.correct)
        #expect(overruled.summary == "2 of 2 right")
    }
}

@Suite("Explain simply")
struct ExplainTests {
    @Test func selectionIsTidiedAndShortOnesSkipped() {
        #expect(ExplainSelection.clean("  word ") == nil)
        #expect(ExplainSelection.clean("The  mitochondria\n\n is the   powerhouse") == "The mitochondria\nis the powerhouse")
    }

    @Test func longSelectionsEndAtASentence() {
        let sentence = "Cells divide by mitosis to grow. "
        let text = String(repeating: sentence, count: 200)
        let cleaned = try! #require(ExplainSelection.clean(text))
        #expect(cleaned.count <= ExplainSelection.maximumLength)
        #expect(cleaned.hasSuffix("grow."))
    }

    @Test func keepsOnlyTermsFromThePassage() {
        let explanation = SimpleExplanation.make(
            text: "Cells  make energy.\n\nThey use sugar.",
            terms: [("Mitochondria", "The cell's power plant"), ("mitochondria", "Again"), ("Quantum flux", "Made up"),
                    ("ATP:", "Energy the cell can use"), ("Respiration", "")],
            passage: "The mitochondria produce ATP through respiration.")
        #expect(explanation.text == "Cells make energy.\n\nThey use sugar.")
        #expect(explanation.terms.map(\.term) == ["Mitochondria", "ATP"])
    }

    @Test func previewQuotesAndShortens() {
        let preview = ExplainSelection.preview(String(repeating: "word ", count: 40), limit: 20)
        #expect(preview.hasPrefix("“"))
        #expect(preview.hasSuffix("…”"))
    }

    @Test func plainTextFromReaderHTML() {
        let html = "<h1>Cells</h1><p>Cells are <b>small</b> &amp; busy.</p><script>x()</script><p>It&#8217;s true&#x21;</p>"
        #expect(HTMLText.plainText(from: html) == "Cells\nCells are small & busy.\nIt’s true!")
    }

    @Test func promptsMentionTheLevel() {
        #expect(StudyPrompts.explainPrompt("Text", level: .simpler, pageTitle: "Biology").contains("12-year-old"))
        #expect(StudyPrompts.quizPrompt(title: "Cells", text: "Body", count: 4, part: 2, of: 3).contains("part 2 of 3"))
    }
}

@Suite("Lecture mode")
struct LectureTests {
    @Test func timestampsReadLikeVideoPlayers() {
        #expect(VideoTimestamp.text(5) == "0:05")
        #expect(VideoTimestamp.text(247.9) == "4:07")
        #expect(VideoTimestamp.text(3_750) == "1:02:30")
        #expect(VideoTimestamp.text(-3) == "0:00")
        #expect(VideoTimestamp.text(.nan) == "0:00")
    }

    @Test func timestampsParse() {
        #expect(VideoTimestamp.seconds(from: "4:07") == 247)
        #expect(VideoTimestamp.seconds(from: "1:02:30") == 3_750)
        #expect(VideoTimestamp.seconds(from: "75") == 75)
        #expect(VideoTimestamp.seconds(from: "1h2m30s") == 3_750)
        #expect(VideoTimestamp.seconds(from: "90s") == 90)
        #expect(VideoTimestamp.seconds(from: "4:75") == nil)
        #expect(VideoTimestamp.seconds(from: "soon") == nil)
        #expect(VideoTimestamp.seconds(from: "") == nil)
    }

    @Test func youTubeLinksShareOneKey() {
        let links = ["https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1&t=90s", "https://youtu.be/dQw4w9WgXcQ?t=4",
                     "https://m.youtube.com/watch?v=dQw4w9WgXcQ", "https://www.youtube.com/shorts/dQw4w9WgXcQ",
                     "https://www.youtube.com/embed/dQw4w9WgXcQ"]
        for link in links {
            #expect(LecturePage.key(for: URL(string: link)!) == "youtube.com/watch?v=dQw4w9WgXcQ")
        }
        #expect(LecturePage.youTubeVideoID(URL(string: "https://www.youtube.com/feed/subscriptions")!) == nil)
        #expect(LecturePage.youTubeVideoID(URL(string: "https://www.youtube.com/watch?v=<script>")!) == nil)
    }

    @Test func otherPagesKeyByHostAndPath() {
        #expect(LecturePage.key(for: URL(string: "https://www.Lectures.test/course/1/?a=b#t=4")!) == "lectures.test/course/1")
        #expect(LecturePage.key(for: URL(string: "https://lectures.test/")!) == "lectures.test")
        #expect(LecturePage.key(for: URL(string: "file:///tmp/a.mp4")!) == nil)
    }

    @Test func linksJumpToTheMoment() {
        let youtube = LecturePage.link(URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=5s")!, at: 247.6)
        #expect(youtube.absoluteString == "https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=247s")
        #expect(LecturePage.link(URL(string: "https://lectures.test/a")!, at: 30).absoluteString == "https://lectures.test/a#t=30")
    }

    @Test func notesStayInTimeOrder() {
        var notes = LectureNotes(page: "lectures.test/a", title: "Cells", url: URL(string: "https://lectures.test/a")!, modified: now)
        notes.add("Second", at: 120, on: now)
        notes.add("First", at: 30, on: now)
        notes.add("   ", at: 10, on: now)
        notes.add("Third", at: 120, on: now)
        #expect(notes.notes.map(\.text) == ["First", "Second", "Third"])
        #expect(notes.notes.first?.stamp == "0:30")
        let id = notes.notes[1].id
        notes.edit(id, text: "Changed", on: now)
        #expect(notes.notes[1].text == "Changed")
        notes.edit(id, text: " ", on: now)
        #expect(notes.notes.count == 2)
        #expect(notes.markdown.contains("- [0:30](https://lectures.test/a#t=30) First"))
    }

    @Test func speedsAreRememberedPerSite() {
        #expect(PlaybackSpeed.site(for: URL(string: "https://www.youtube.com/watch?v=x")!) == "youtube.com")
        var speeds = PlaybackSpeed.remember(1.5, for: "youtube.com", in: [:])
        #expect(speeds == ["youtube.com": 1.5])
        speeds = PlaybackSpeed.remember(1.2500000001, for: "coursera.org", in: speeds)
        #expect(speeds["coursera.org"] == 1.25)
        speeds = PlaybackSpeed.remember(1, for: "youtube.com", in: speeds)
        #expect(speeds["youtube.com"] == nil)
        #expect(PlaybackSpeed.remember(.nan, for: "a.test", in: speeds) == speeds)
        #expect(PlaybackSpeed.clamped(16) == 4)
        #expect(PlaybackSpeed.label(1.5) == "1.5×")
        #expect(PlaybackSpeed.label(2) == "2×")
        #expect(PlaybackSpeed.label(0.75) == "0.75×")
    }
}

@Suite("Transcripts")
struct TranscriptTests {
    @Test func cuesAreCleanedDedupedAndJoined() {
        let lines = Transcript.lines(fromCues: [
            (0, "<v Speaker>Today we look at</v>"), (2, "cells and"), (2.5, "cells and"), (4, "how they divide."),
            (11, "[Music]"), (12, "Next, mitosis &amp; meiosis."), (30, "Questions?"),
        ])
        #expect(lines.map(\.text) == ["Today we look at cells and how they divide.", "Next, mitosis & meiosis.", "Questions?"])
        #expect(lines.map(\.start) == [0, 12, 30])
    }

    @Test func readsYouTubeJSON() {
        let json = #"{"events":[{"tStartMs":0,"dDurationMs":2000,"segs":[{"utf8":"Hello "},{"utf8":"class."}]},{"tStartMs":1500},{"tStartMs":9000,"segs":[{"utf8":"\n"}]},{"tStartMs":10000,"segs":[{"utf8":"Let's begin."}]}]}"#
        let lines = Transcript.lines(fromYouTubeJSON: Data(json.utf8))
        #expect(lines == [TranscriptLine(start: 0, text: "Hello class."), TranscriptLine(start: 10, text: "Let's begin.")])
        #expect(Transcript.lines(fromYouTubeJSON: Data("nope".utf8)).isEmpty)
    }

    @Test func readsTimedTextXML() {
        let xml = #"<?xml version="1.0"?><transcript><text start="0.5" dur="2">It&amp;#39;s day one.</text><text start="9" dur="1">Bye!</text></transcript>"#
        #expect(Transcript.lines(fromTimedTextXML: xml).map(\.text) == ["It's day one.", "Bye!"])
    }

    @Test func readsAPanelsLabels() {
        let lines = Transcript.lines(fromLabeled: [("0:00", "Welcome."), ("1:05", "Chapter one."), ("bad", "Skipped")])
        #expect(lines.map(\.start) == [0, 65])
    }

    @Test func findsTheLinePlaying() {
        let lines = [TranscriptLine(start: 0, text: "a"), TranscriptLine(start: 10, text: "b"), TranscriptLine(start: 20, text: "c")]
        #expect(Transcript.index(at: 15, in: lines) == 1)
        #expect(Transcript.index(at: 20, in: lines) == 2)
        #expect(Transcript.index(at: 999, in: lines) == 2)
        #expect(Transcript.index(at: -1, in: lines) == nil)
        #expect(Transcript.search("B", in: lines).map(\.text) == ["b"])
    }
}

/// Dates far from 2001 lose a little precision in arithmetic.
private func close(_ value: Double?, _ expected: Double) -> Bool {
    guard let value else { return false }
    return abs(value - expected) < 0.001
}

@Suite("Study sessions")
struct StudySessionTests {
    @Test func runsWorkThenBreakThenWaits() {
        var session = StudySession(plan: StudyPlan(), start: now)
        #expect(session.phase == .work)
        #expect(session.blocksDistractions)
        #expect(close(session.remaining(at: now.addingTimeInterval(60)), 24 * 60))
        #expect(session.label(at: now.addingTimeInterval(60)) == "Studying · 24:00")
        var result = session.advance(to: now.addingTimeInterval(25 * 60))
        #expect(result.events == [.workEnded(block: 1)])
        #expect(result.studied == 25 * 60)
        #expect(session.phase == .rest)
        #expect(!session.blocksDistractions)
        #expect(session.label(at: now.addingTimeInterval(26 * 60)) == "Break · 4:00")
        result = session.advance(to: now.addingTimeInterval(31 * 60))
        #expect(result.events == [.breakEnded])
        #expect(session.phase == .ready)
        #expect(session.remaining(at: now.addingTimeInterval(40 * 60)) == nil)
        #expect(session.label(at: now) == "Ready for block 2")
    }

    @Test func aLongSleepDoesNotPileUpHours() {
        var session = StudySession(plan: StudyPlan(), start: now)
        let result = session.advance(to: now.addingTimeInterval(8 * 3600))
        #expect(result.events == [.workEnded(block: 1), .breakEnded])
        #expect(result.studied == 25 * 60)
        #expect(session.advance(to: now.addingTimeInterval(9 * 3600)).events.isEmpty)
    }

    @Test func pauseKeepsTheTimeLeft() {
        var session = StudySession(plan: StudyPlan(workMinutes: 25, breakMinutes: 5), start: now)
        session.pause(at: now.addingTimeInterval(600))
        #expect(session.isPaused)
        #expect(!session.blocksDistractions)
        #expect(close(session.remaining(at: now.addingTimeInterval(3_000)), 900))
        #expect(session.advance(to: now.addingTimeInterval(9_000)).events.isEmpty)
        session.resume(at: now.addingTimeInterval(3_000))
        #expect(close(session.remaining(at: now.addingTimeInterval(3_000)), 900))
        #expect(close(session.phaseEnds?.timeIntervalSince(now), 3_900))
        #expect(abs(session.progress(at: now.addingTimeInterval(3_000)) - 0.4) < 0.0001)
    }

    @Test func skippingCountsOnlyTimeSpent() {
        var session = StudySession(plan: StudyPlan(), start: now)
        #expect(close(session.skip(at: now.addingTimeInterval(600)), 600))
        #expect(session.phase == .rest)
        #expect(session.completedBlocks == 1)
        #expect(session.skip(at: now.addingTimeInterval(700)) == 0)
        #expect(session.phase == .work)
        #expect(close(session.studiedSoFar(at: now.addingTimeInterval(760)), 60))
    }

    @Test func planLengthsAreKeptSensible() {
        #expect(StudyPlan(workMinutes: 0, breakMinutes: 500) == StudyPlan(workMinutes: 1, breakMinutes: 60))
        let decoded = try? JSONDecoder().decode(StudyPlan.self, from: Data(#"{"workMinutes":50}"#.utf8))
        #expect(decoded == StudyPlan(workMinutes: 50, breakMinutes: 5))
    }

    @Test func noticesAreGentle() {
        let notice = StudySession.notice(for: .workEnded(block: 2), plan: StudyPlan())
        #expect(notice.title == "Time for a break")
        #expect(notice.body.contains("2 blocks"))
        #expect(notice.body.contains("5 minutes"))
    }
}

@Suite("School hours")
struct SchoolHoursTests {
    func date(_ weekday: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        // 2027-01-04 is a Monday; weekday 2 = Monday.
        var parts = DateComponents(year: 2027, month: 1, day: 4 + (weekday + 5) % 7, hour: hour, minute: minute)
        parts.timeZone = TimeZone(identifier: "UTC")
        return utc.date(from: parts)!
    }

    @Test func weekdaysEightToThree() {
        let hours = SchoolHours(isOn: true)
        #expect(hours.contains(date(2, 8), calendar: utc))
        #expect(hours.contains(date(6, 14, 59), calendar: utc))
        #expect(!hours.contains(date(6, 15), calendar: utc))
        #expect(!hours.contains(date(2, 7, 59), calendar: utc))
        #expect(!hours.contains(date(7, 10), calendar: utc)) // Saturday
        #expect(!hours.contains(date(1, 10), calendar: utc)) // Sunday
    }

    @Test func limitsApplyAlwaysWithoutASchedule() {
        #expect(SchoolHours(isOn: false).limitsApply(at: date(7, 22), calendar: utc))
        #expect(!SchoolHours(isOn: true).limitsApply(at: date(7, 22), calendar: utc))
        #expect(SchoolHours(isOn: true).limitsApply(at: date(3, 9), calendar: utc))
    }

    @Test func hoursAcrossMidnightBelongToTheDayTheyStart() {
        let night = SchoolHours(isOn: true, days: [6], start: 22 * 60, end: 2 * 60) // Friday night
        #expect(night.contains(date(6, 23), calendar: utc))
        #expect(night.contains(date(7, 1), calendar: utc)) // early Saturday
        #expect(!night.contains(date(7, 3), calendar: utc))
        #expect(!night.contains(date(6, 1), calendar: utc)) // early Friday belongs to Thursday
    }

    @Test func summaries() {
        let locale = Locale(identifier: "en_US")
        #expect(SchoolHours(isOn: true).summary(calendar: utc, locale: locale) == "Weekdays, 8:00\u{202F}AM–3:00\u{202F}PM"
                || SchoolHours(isOn: true).summary(calendar: utc, locale: locale) == "Weekdays, 8:00 AM–3:00 PM")
        #expect(SchoolHours(days: [2, 4, 6]).summary(calendar: utc, locale: locale).hasPrefix("Mon, Wed, Fri, "))
        #expect(SchoolHours(days: []).summary(calendar: utc) == "No days picked")
        #expect(SchoolHours(days: [2, 3, 4, 5, 6, 7]).summary(calendar: utc, locale: locale).hasPrefix("Mon–Sat, "))
        #expect(SchoolHours(days: [2, 3, 4, 6]).summary(calendar: utc, locale: locale).hasPrefix("Mon–Wed, Fri, "))
        #expect(SchoolHours(days: [2, 3]).summary(calendar: utc, locale: locale).hasPrefix("Mon, Tue, "))
    }

    @Test func badSavedValuesAreFixed() throws {
        let decoded = try JSONDecoder().decode(SchoolHours.self, from: Data(#"{"isOn":true,"days":[0,2,9],"start":-5}"#.utf8))
        #expect(decoded.days == [2])
        #expect(decoded.start == 0)
        #expect(decoded.end == 15 * 60)
    }
}

@Suite("Weekly study summary")
struct StudyLogTests {
    @Test func totalsTheWeekAndComparesWithLastWeek() {
        var log = StudyLog()
        let friday = now
        log.record(50 * 60, at: friday, calendar: utc)
        log.record(25 * 60, at: friday, calendar: utc)
        log.record(60 * 60, at: utc.date(byAdding: .day, value: -2, to: friday)!, calendar: utc)
        log.record(30 * 60, at: utc.date(byAdding: .day, value: -7, to: friday)!, calendar: utc)
        let week = log.week(containing: friday, calendar: utc)
        #expect(week.days.count == 7)
        #expect(utc.component(.weekday, from: week.days[0].date) == 2) // starts on Monday
        #expect(week.total == 135 * 60)
        #expect(week.previousTotal == 30 * 60)
        #expect(week.best?.seconds == 4_500) // Friday, 75 minutes
        #expect(week.days.filter(\.isFuture).count == 2) // Saturday and Sunday
        #expect(week.summary == "2 h 15 min this week, 1 h 45 min more than last week.")
    }

    @Test func streakCountsDaysInARow() {
        var log = StudyLog()
        for offset in 1...3 { log.record(600, at: utc.date(byAdding: .day, value: -offset, to: now)!, calendar: utc) }
        #expect(log.streak(endingAt: now, calendar: utc) == 3) // today not studied yet doesn't break it
        log.record(600, at: now, calendar: utc)
        #expect(log.streak(endingAt: now, calendar: utc) == 4)
    }

    @Test func keepsTwelveWeeksOnly() {
        var log = StudyLog()
        log.record(600, at: utc.date(byAdding: .day, value: -200, to: now)!, calendar: utc)
        log.record(600, at: now, calendar: utc)
        #expect(log.days.count == 1)
    }

    @Test func emptyWeeksSaySo() {
        #expect(StudyLog().week(containing: now, calendar: utc).summary == "No study sessions yet this week.")
    }

    @Test func durations() {
        #expect(StudyDuration.text(45 * 60) == "45 min")
        #expect(StudyDuration.text(2 * 3600) == "2 h")
        #expect(StudyDuration.text(200 * 60) == "3 h 20 min")
    }

    @Test func studySettingsDecodeFromOlderSettings() throws {
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(settings.study == StudySettings())
        #expect(settings.study.plan == StudyPlan(workMinutes: 25, breakMinutes: 5))
        #expect(settings.isEnabled(.studySessions))
        #expect(settings.assistantMode(.quizzes) == .off) // the assistant is opt-in
        var on = settings
        on.setEnabled(.assistant, true)
        #expect(on.assistantMode(.explainSimply) == .onRequest)
        #expect(AssistantTool.quizzes.supportedModes == [.off, .onRequest])
    }
}
