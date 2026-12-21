import Assistant
import BrowserCore
import DesignSystem
import SwiftUI
import WebKit

/// Each selected reading contributes its own questions, with the original page retained for saved cards.
struct ReadingPractice: View {
    let model: BrowserWindowModel
    let assignment: StudentAssignment
    @State private var selected = Set<UUID>()
    @State private var task: Task<Void, Never>?
    @State private var status = ""
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Practice questions").wispTitleFont(17)
            Text("Pick up to six readings. Uses saved quotes first, otherwise text from the open tab. Runs on this Mac.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(assignment.readings) { reading in
                        let usable = canRead(reading)
                        Toggle(isOn: Binding(get: { selected.contains(reading.id) }, set: { on in
                            if on { selected.insert(reading.id) } else { selected.remove(reading.id) }
                        })) {
                            HStack {
                                Text(reading.source.title).lineLimit(1)
                                Spacer()
                                Text(usable ? (reading.quotes.isEmpty ? "Open page" : "Quotes") : "Open first")
                                    .foregroundStyle(.secondary).font(.caption)
                            }
                        }.toggleStyle(.wispCheckbox)
                        .disabled(!selected.contains(reading.id) && (!usable || selected.count >= 6))
                    }
                }
            }.frame(height: 180).disabled(task != nil)
            if !status.isEmpty { Text(status).font(.callout).foregroundStyle(.secondary).lineLimit(3) }
            HStack {
                Button("Cancel") { task?.cancel(); dismiss() }
                Spacer()
                Button("Make quiz") { makeQuiz() }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                    .disabled(selected.isEmpty || task != nil)
            }
        }.padding(20).frame(width: 464)
        .onDisappear { task?.cancel() }
    }

    private func canRead(_ reading: BinderReading) -> Bool {
        let url = reading.source.url
        guard !model.isProtected(url), model.boardAllows(url) else { return false }
        return !reading.quotes.isEmpty || model.store.tabs.contains { reading.matches($0.url) && reading.matches(model.liveWebView(for: $0.id)?.url) }
    }

    private func makeQuiz() {
        guard model.assistantIsAvailable else { status = AssistantAvailability.status.message ?? "Assistant unavailable"; return }
        let space = model.spaceID
        let readings = assignment.readings.filter { selected.contains($0.id) }
        task = Task {
            defer { task = nil }
            var drafts: [StudyItemDraft] = []
            var sources: [String: CitationSource] = [:]
            for (i, reading) in readings.enumerated() {
                guard !Task.isCancelled, model.canQuiz, model.spaceID == space, canRead(reading) else { return }
                status = "Making questions · \(i + 1) of \(readings.count)"
                let source = reading.source
                var text = reading.quotes.joined(separator: "\n")
                if text.isEmpty, let tab = model.store.tabs.first(where: { reading.matches($0.url) }),
                   let web = model.liveWebView(for: tab.id), reading.matches(web.url), !web.isLoading,
                   !model.isProtected(web.url), let page = await PageReader.read(web), !model.isProtected(page.url), reading.matches(page.url), web.url == page.url {
                    text = page.text
                }
                guard !text.isEmpty else { status = "Open \(source.title) and try again."; return }
                let page = PageText(title: source.title, url: source.url, text: String(text.prefix(5400)))
                do {
                    let items = try await QuizMaker.items(for: page)
                    guard !items.isEmpty else { status = "Not enough information in \(source.title)."; return }
                    for item in items.prefix(max(2, 8 / readings.count)) where sources[item.question] == nil {
                        drafts.append(item)
                        sources[item.question] = source
                    }
                } catch { status = QuizMaker.message(for: error); return }
            }
            guard !Task.isCancelled, model.spaceID == space, model.canQuiz, model.canUseBoards else { return }
            let items = QuizBuilder.clean(drafts, limit: 12)
            guard !items.isEmpty else { status = "Try a longer passage."; return }
            let state = model.study
            state.makingTask?.cancel()
            state.source = (assignment.title, nil)
            state.readingSources = sources
            state.problem = nil
            state.status = nil
            state.items = items
            state.questions = QuizBuilder.quiz(from: items)
            state.savedFronts = []
            state.resetCards()
            state.screen = .quiz
            dismiss()
            model.closeAppPage()
            model.openStudyPanel()
        }
    }
}
