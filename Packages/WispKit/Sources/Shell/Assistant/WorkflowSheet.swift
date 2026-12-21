import BrowserCore
import DesignSystem
import SwiftUI

/// Save instructions by Space, never the selected pages. Running one always returns to the source picker.
struct WorkflowSheet: View {
    let file: SpaceFile<[ResearchWorkflow]>
    @Binding var question: String
    @State private var name = ""
    @State private var prompt = ""
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Workflows", systemImage: "text.badge.star").wispTitleFont(17)
            Text("In this Space, type ?/ in ⌘T to use a saved question. Choose sources each time.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(file.value) { workflow in
                        HStack {
                            Button("?/\(workflow.name)") { question = workflow.prompt; dismiss() }.buttonStyle(.wispLink)
                            Spacer()
                            Button("Edit") { name = workflow.name; prompt = workflow.prompt }
                            Button("Delete", role: .destructive) {
                                file.value.removeAll { $0.id == workflow.id }
                                file.save()
                            }
                        }
                        Text(workflow.prompt).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                    }
                }
            }.frame(height: file.value.isEmpty ? 0 : 128)
            TextField("Name, e.g. fact-check", text: $name)
            TextField("Instructions", text: $prompt, axis: .vertical).lineLimit(2...5)
            Text(file.error ?? "Use letters, numbers or hyphens for the name. Up to 500 characters for instructions.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                let item = ResearchWorkflow(name: name, prompt: prompt)
                Button(file.value.contains { $0.id == item?.id } ? "Update" : "Save") {
                    guard let item else { return }
                    file.value.removeAll { $0.id == item.id }
                    file.value.append(item)
                    if file.save() { name = ""; prompt = "" }
                }.disabled(item == nil || !file.valid).buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 428).onAppear { prompt = question }
    }
}

extension BrowserWindowModel {
    var usesWorkflowPrefix: Bool { commandBar.text.drop(while: { $0.isWhitespace }).hasPrefix("?/") }

    /// These Ask rows are consumed locally before ordinary questions, with no completion, prefetch or web search.
    func workflowRows() -> [CommandSuggestion] {
        guard canUseBoards, assistantMode(.compareTabs) != .off else { return [] }
        let file = SpaceBoards.workflows(spaceID)
        let matches = ResearchWorkflow.matches(commandBar.text.trimmingCharacters(in: .whitespaces), in: file.value)
        return matches.prefix(8).map { .ask(question: "?/" + $0.name) } + [.ask(question: "Manage workflows…")]
    }

    func openWorkflow(_ title: String) {
        guard canUseBoards, assistantMode(.compareTabs) != .off else { return }
        let workflow = SpaceBoards.workflows(spaceID).value.first { "?/" + $0.name == title }
        researchTabs(workflow?.prompt ?? "")
        research?.editingWorkflows = workflow == nil
    }
}
