import BrowserCore
import DesignSystem
import Notes
import Study
import SwiftUI

/// The start page's heading on lined and graph paper: the day and a hand-written line in Study, a terse
/// "Back to building." in Dev.
struct PlaceStartHeader: View {
    let model: BrowserWindowModel
    let place: SpacePlace
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: place == .dev ? 4 : 6) {
                if place == .dev {
                    Text("~/" + (model.currentSpace?.name ?? "dev").lowercased().replacingOccurrences(of: " ", with: "-"))
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(paper?.ink(scheme) ?? .secondary)
                }
                Text(PlaceVoice.heading(for: place, date: context.date))
                    .wispDisplayFont(place == .dev ? 34 : 38)
                    .foregroundStyle(WispPalette.ink)
                Text(line(at: context.date))
                    .font(.wispTagline(15))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func line(at date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        let snapshot = StudySnapshot(model: model)
        return PlaceVoice.line(for: place, hour: hour, cardsDue: snapshot.cardsDue,
                               lecture: snapshot.lecture.map { "“\($0.title)”" },
                               studyingMinutesLeft: snapshot.minutesLeft(at: date))
    }
}

/// What the Study start page knows about your day. Read only when a Study start page is on screen; the decks
/// and notes files are only opened if they already exist and their features are on.
@MainActor
struct StudySnapshot {
    var cardsDue = 0
    var cardsTotal = 0
    var lecture: LectureNotes?
    var quizTab: BrowserTab?
    var session: StudySession?

    init(model: BrowserWindowModel) {
        if model.canQuiz, let tools = model.studyTools, StudyDeckStore.exists(at: StudyTools.decksURL) {
            let counts = tools.decks.counts(in: model.spaceID)
            cardsDue = counts.due
            cardsTotal = counts.total
        }
        if model.isEnabled(.lectureMode), let tools = model.powerTools {
            lecture = tools.notes.lectures.max { $0.modified < $1.modified }
        }
        session = model.studyTools?.session
        let order = model.store.recentOrder
        quizTab = model.store.regularTabs
            .filter { $0.isReaderAvailable && $0.url != nil }
            .min { (order.firstIndex(of: $0.id) ?? .max) < (order.firstIndex(of: $1.id) ?? .max) }
    }

    func minutesLeft(at date: Date) -> Int? {
        session?.remaining(at: date).map { max(1, Int(($0 / 60).rounded(.up))) }
    }
}

/// The place's own row on the start page: Study's "Today" cards, Dev's servers, repos and docs. Everyday has
/// none: the clock and your sites are enough.
struct PlaceDesk: View {
    let model: BrowserWindowModel
    let place: SpacePlace
    let width: CGFloat

    var body: some View {
        switch place {
        case .study: StudyDesk(model: model, width: width)
        case .dev: DevDeskView(model: model, width: width)
        case .everyday: EmptyView()
        }
    }
}

/// One card on the desk: a small label, a title, a line under it, and what clicking does.
struct DeskCard: View {
    let label: String
    let title: String
    let detail: String
    var action: (() -> Void)?
    @State private var hovering = false
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let active = hovering && action != nil
        Button { action?() } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(label.uppercased())
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 100, alignment: .topLeading)
            .background {
                ZStack {
                    // A hard ink edge on hover instead of a blurred shadow: paper, not glass.
                    shape.fill(Color.primary.opacity(scheme == .dark ? 0.4 : 0.85)).offset(x: 3, y: 3).opacity(active ? 1 : 0)
                    shape.fill((paper?.sheet(scheme) ?? Color(nsColor: .windowBackgroundColor))
                        .mix(with: .white, by: scheme == .dark ? 0.04 : 0.55))
                    shape.strokeBorder(Color.primary.opacity(active ? 0.8 : 0.1), lineWidth: active ? 1.25 : 0.75)
                }
            }
            .offset(x: active ? -1 : 0, y: active ? -1 : 0)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityElement(children: .combine)
    }
}

/// Study's "Today": keep watching your last lecture, cards due, a study session, and Quiz me on an open reading.
/// Each card falls back to a one-line "here's what this does" when there's nothing waiting, so the study tools
/// are always one click from the new tab.
private struct StudyDesk: View {
    let model: BrowserWindowModel
    let width: CGFloat

    var body: some View {
        let cards = self.cards
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("TODAY").font(.system(size: 10.5, weight: .bold)).tracking(0.9).foregroundStyle(.tertiary)
                Spacer()
                Button("Student Desk") { model.openBoard(.studentDesk) }.buttonStyle(.wispLink)
            }.frame(width: width)
            HStack(alignment: .top, spacing: 10) {
                ForEach(cards.indices, id: \.self) { index in
                    let card = cards[index]
                    DeskCard(label: card.label, title: card.title, detail: card.detail, action: card.action)
                }
            }
            .frame(width: width)
        }
    }

    private struct Card {
        let label: String
        let title: String
        let detail: String
        let action: (() -> Void)?
    }

    private var cards: [Card] {
        let snapshot = StudySnapshot(model: model)
        var cards: [Card] = []
        if model.isEnabled(.lectureMode) {
            if let lecture = snapshot.lecture {
                let last = lecture.notes.max { $0.seconds < $1.seconds }
                cards.append(Card(label: "Keep watching", title: lecture.title,
                                  detail: last.map { "at \($0.stamp) · \(lecture.notes.count) notes" } ?? "Your notes",
                                  action: { model.openLecture(lecture, at: last?.seconds) }))
            } else {
                cards.append(Card(label: "Lecture notes", title: "Notes that jump to the moment",
                                  detail: "Open a lecture video, then Lecture notes", action: nil))
            }
        }
        if model.canQuiz {
            if snapshot.cardsDue > 0 {
                let minutes = max(1, snapshot.cardsDue * 20 / 60)
                cards.append(Card(label: "Review", title: "\(snapshot.cardsDue) \(snapshot.cardsDue == 1 ? "card" : "cards") due",
                                  detail: "About \(minutes) min", action: { model.perform(.reviewCards) }))
            } else if snapshot.cardsTotal > 0 {
                cards.append(Card(label: "Review", title: "All caught up",
                                  detail: "\(snapshot.cardsTotal) cards in this Space", action: nil))
            } else {
                cards.append(Card(label: "Flashcards", title: "Cards from any reading",
                                  detail: "Quiz me makes them for you", action: nil))
            }
        }
        if model.isEnabled(.studySessions) {
            if let minutes = snapshot.minutesLeft(at: .now) {
                cards.append(Card(label: "Studying", title: "\(minutes) min left",
                                  detail: "Pause or end it from the sidebar", action: nil))
            } else {
                let plan = model.settings.settings.study.plan
                cards.append(Card(label: "Focus", title: "Start a study session",
                                  detail: "\(plan.workMinutes) min, distractions blocked",
                                  action: { model.perform(.studySession) }))
            }
        } else if model.isEnabled(.focus) {
            cards.append(Card(label: "Focus", title: "Just the page", detail: "Distracting sites blocked",
                              action: { model.perform(.focus) }))
        }
        if model.canQuiz, let tab = snapshot.quizTab {
            cards.append(Card(label: "Quiz me", title: tab.displayTitle, detail: "From your open tab", action: {
                model.select(tab.id)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    model.perform(.quizMe)
                }
            }))
        } else if model.isEnabled(.explainSimply) {
            cards.append(Card(label: "Explain simply", title: "Stuck on a sentence?",
                              detail: "Right-click it and pick Explain Simply", action: nil))
        }
        if cards.count < 4, model.isEnabled(.notes) {
            cards.append(Card(label: "Notes", title: "A scratchpad per site", detail: "Jot things down as you read",
                              action: { model.perform(.notes) }))
        }
        return Array(cards.prefix(4))
    }
}

/// Dev's desk: local servers you've opened, repos you've been in, and docs you've read, from recent history.
private struct DevDeskView: View {
    let model: BrowserWindowModel
    let width: CGFloat
    @State private var desk = DevDesk()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            column("Running", desk.servers, mono: true, empty: "Open localhost and it shows up here.")
            column("Repos", desk.repos, mono: false, empty: "Repos you visit on GitHub show up here.")
            column("Docs", desk.docs, mono: false, empty: "Type !mdn or !gh to search the docs.")
        }
        // Equal heights: each column as tall as the tallest one's content, never stretched to fill the page.
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width)
        .task(id: model.library.historyRevision) {
            let entries = await model.library.recentHistory(limit: 400)
            let fresh = DevDesk.from(entries)
            if fresh != desk { desk = fresh }
        }
    }

    private func column(_ title: String, _ items: [DevDesk.Item], mono: Bool, empty: String) -> some View {
        DevColumn(title: title, items: items, mono: mono, empty: empty) { item in
            model.dismissCommandBar()
            model.open(item.url, inBackground: NSEvent.modifierFlags.contains(.command))
        }
    }
}

private struct DevColumn: View {
    let title: String
    let items: [DevDesk.Item]
    let mono: Bool
    let empty: String
    let open: (DevDesk.Item) -> Void
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.7)
                .foregroundStyle(.tertiary)
            if items.isEmpty {
                Text(empty)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(items) { item in
                DevRow(item: item, mono: mono, open: open)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity, alignment: .topLeading)
        .background {
            shape.fill(scheme == .dark ? Color.white.opacity(0.035) : Color.white.opacity(0.75))
                .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75) }
        }
    }
}

private struct DevRow: View {
    let item: DevDesk.Item
    let mono: Bool
    let open: (DevDesk.Item) -> Void
    @State private var hovering = false
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button { open(item) } label: {
            HStack(spacing: 6) {
                if mono {
                    Circle().fill(paper?.ink(scheme) ?? .green).frame(width: 5, height: 5)
                }
                Text(item.title)
                    .font(mono ? .system(size: 12, weight: .medium, design: .monospaced) : .system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .underline(hovering)
                Spacer(minLength: 4)
                Text(item.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(item.url.absoluteString)
    }
}

/// A first-use tip on the start page, written by hand in the margin, with a "Got it" that retires it for good.
struct StartPageHintNote: View {
    let model: BrowserWindowModel
    @State private var hint: FirstUseHint?
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        HStack {
            Spacer()
            // Gone once the person has done what it says.
            if let hint, !hint.isRetired(in: model.discovery) {
                MarginNote(text: hint.message, paper: paper) {
                    model.recordDiscovery { $0.dismiss(hint.id) }
                    withMotion(motion) { self.hint = nil }
                }
                .padding(.trailing, 36)
                .padding(.bottom, 30)
                .transition(.opacity.combined(with: .offset(x: 0, y: 6)))
            }
        }
        .task(id: model.spaceID) {
            try? await Task.sleep(for: .milliseconds(600))
            let next = FirstUseHint.next(state: model.discovery, context: model.hintContext(onStartPage: true), now: .now)
            guard next != hint else { return }
            withMotion(motion) { hint = next }
            if let next { model.recordDiscovery { $0.markShown(next.id, at: .now) } }
        }
    }
}

/// A short note in the margin: hand-written on paper (in the place's ink), plain text without paper.
struct MarginNote: View {
    let text: String
    let paper: WispPaper?
    let dismiss: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = paper?.ink(scheme) ?? Color.secondary
        VStack(alignment: .trailing, spacing: 6) {
            Text(paper?.place == .study ? "psst — " + text.prefix(1).lowercased() + text.dropFirst() : text)
                .font(.wispTagline(13))
                .foregroundStyle(ink)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 260, alignment: .trailing)
                .fixedSize(horizontal: false, vertical: true)
            Button("Got it", action: dismiss)
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ink)
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .overlay { Capsule().strokeBorder(ink.opacity(0.7), lineWidth: 1) }
        }
        .rotationEffect(.degrees(paper == nil ? 0 : -1.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tip: \(text)")
        .accessibilityAction(named: "Got it", dismiss)
    }
}
