import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// Review the precise sources before reading. The resulting brief exists only until the sheet closes or is saved.
struct ResearchSheet: View {
    let model: BrowserWindowModel
    let request: ResearchRequest
    @State private var picked: [UUID] = []
    @State private var question = ""
    @State private var brief: ResearchBrief?
    @State private var changes: PageChanges?
    @State private var problem: String?
    @State private var task: Task<Void, Never>?
    @State private var copied = false
    @State private var workflows = false
    @Environment(\.wispDismiss) private var dismiss

    private var selected: [ResearchRequest.Source] {
        picked.compactMap { id in request.sources.first { $0.id == id } }
    }
    private var prompt: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canRead: Bool { !picked.isEmpty && selected.allSatisfy { request.current($0, in: model) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(request.title, systemImage: "sparkles").wispTitleFont(17)
                Spacer()
                if task == nil, brief == nil, changes == nil, request.tabs, model.canUseBoards {
                    Button("Workflows…") { workflows = true }.wispHelp("Save a question for ⌘T · ?/")
                }
            }
            if let brief {
                ResearchResults(model: model, request: request, sources: selected, brief: brief)
            } else if let changes {
                differences(changes)
            } else if task != nil {
                WispThinking("Reading selected sources…", size: .large)
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                chooser
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(.secondary) }
            HStack {
                if brief != nil || changes != nil {
                    Button("Back") { brief = nil; changes = nil; copied = false; problem = nil }
                    Spacer()
                    if let brief {
                        if let save = request.saveToCanvas {
                            Button("Add note") { save(brief.markdown); dismiss() }
                        }
                        Button(copied ? "Copied" : "Copy") {
                            NSPasteboard.general.clearContents()
                            copied = NSPasteboard.general.setString(brief.markdown, forType: .string)
                        }
                        Button("Save Markdown…") { export(brief) }
                    }
                    Button("Done") { dismiss() }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                } else {
                    Label("On this Mac", systemImage: "lock").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { task?.cancel(); dismiss() }
                    if task == nil {
                        if picked.count == 2 {
                            Button("Show differences") { start(diff: true) }.disabled(!canRead)
                        }
                        Button("Ask") { start(diff: false) }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                            .disabled(!canRead || prompt.isEmpty || prompt.count > 500)
                    }
                }
            }
        }
        .padding(20).frame(width: 552)
        .onAppear { picked = request.picked; question = request.question; workflows = request.editingWorkflows }
        .wispSheet(isPresented: $workflows) {
            if model.canUseBoards { WorkflowSheet(file: SpaceBoards.workflows(request.space), question: $question) }
        }
        .onDisappear { task?.cancel() }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Ask a question or describe your research…", text: $question, axis: .vertical)
                .lineLimit(1...4).textFieldStyle(.roundedBorder)
            if prompt.count > 500 { Text("Keep your question under 500 characters.").font(.caption) }
            HStack {
                Button("Summarize") { question = "Summarize the key points of each source." }
                Button("Compare") { question = "What are the most important differences between these sources?" }
                Button("Research brief") { question = "Write a research brief. Synthesize the main findings, conflicting claims and gaps." }
            }.controlSize(.small)
            WispDivider()
            HStack {
                Text("Sources").font(.headline)
                Text("\(picked.count) of \(ResearchBrief.limit)").foregroundStyle(.secondary)
                Spacer()
                if !picked.isEmpty { Button("Clear") { picked = [] }.buttonStyle(.wispLink) }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    ForEach(request.sources) { source in
                        let selected = picked.contains(source.id)
                        let ready = request.current(source, in: model)
                        Toggle(isOn: Binding(get: { picked.contains(source.id) }, set: { on in
                            picked.removeAll { $0 == source.id }
                            if on && picked.count < ResearchBrief.limit { picked.append(source.id) }
                        })) {
                            HStack {
                                Text(source.title).lineLimit(1)
                                Spacer()
                                Text(ready ? source.url?.host() ?? "Note" : "Open first").lineLimit(1)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.wispCheckbox)
                        .disabled(!selected && (!ready || picked.count >= ResearchBrief.limit))
                    }
                }
            }
            .frame(height: 172)
            .overlay {
                if request.sources.isEmpty {
                    Text(request.tabs ? "Open a web page in this Space first." : "Add text or open a website preview first.")
                        .foregroundStyle(.secondary)
                }
            }
            Text("Uses excerpts from selected sources. Check citations before sharing. Saved links include URL queries.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func differences(_ changes: PageChanges) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if changes.truncated { Text("Showing changes within the first 600 passages per source.").foregroundStyle(.secondary) }
                if changes.added.isEmpty && changes.removed.isEmpty { Text("No changes in the text compared.") }
                changedLines(changes.removed, title: selected[0].title, sign: "−", color: .red)
                changedLines(changes.added, title: selected[1].title, sign: "+", color: .green)
            }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
        }.frame(height: 326)
    }

    private func changedLines(_ lines: [String], title: String, sign: String, color: Color) -> some View {
        LazyVStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).lineLimit(2)
            ForEach(lines.indices, id: \.self) { index in
                Text("\(sign)  \(lines[index])").padding(5).frame(maxWidth: .infinity, alignment: .leading)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
            }
        }
    }

    private func start(diff: Bool) {
        guard task == nil, canRead, !diff || selected.count == 2 else { return }
        if !diff, !model.assistantIsAvailable { problem = AssistantAvailability.status.message; return }
        problem = nil
        task = Task {
            defer { task = nil }
            var pages: [PageText] = []
            for source in selected {
                guard !Task.isCancelled, request.current(source, in: model),
                      let page = await source.read(), request.current(source, in: model) else {
                    problem = "Couldn’t read “\(source.title.prefix(50))”. Reopen it or deselect it."
                    return
                }
                pages.append(page)
            }
            guard !Task.isCancelled else { return }
            guard canRead else { problem = "A source changed. Reopen this window and pick your sources again."; return }
            if diff {
                let pair = pages
                changes = await Task.detached { PageChanges(before: pair[0].text, after: pair[1].text) }.value
                return
            }
            do {
                let result = try await ResearchAssistant.read(pages, question: prompt)
                guard !Task.isCancelled, request.available(in: model) else { return }
                guard canRead else { problem = "A source changed. Reopen this window and pick your sources again."; return }
                if result.findings.isEmpty { problem = "No sources were cited. Try a more specific question." }
                else { brief = result }
            } catch { problem = TabComparer.message(for: error) }
        }
    }

    private func export(_ brief: ResearchBrief) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(Brand.name) research.md"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try brief.markdown.write(to: url, atomically: true, encoding: .utf8) }
        catch { problem = error.localizedDescription }
    }
}

struct ResearchSheets: ViewModifier {
    let model: BrowserWindowModel

    func body(content: Content) -> some View {
        content
            .wispSheet(item: Binding(get: { model.selectionQuestion }, set: { model.selectionQuestion = $0 })) { item in
                if item.space == model.spaceID, item.provider == model.chatEngine, model.asksQuestions,
                   !model.isLockedOut, model.panicCover == nil {
                    SelectionQuestionSheet(model: model, item: item)
                } else { Color.clear.onAppear { model.selectionQuestion = nil } }
            }
            .wispSheet(item: Binding(get: { model.research }, set: { model.research = $0 })) { request in
                if request.available(in: model) { ResearchSheet(model: model, request: request) }
            }
            .onChange(of: model.research?.available(in: model)) { _, available in
                if available == false { model.research = nil }
            }
    }
}
