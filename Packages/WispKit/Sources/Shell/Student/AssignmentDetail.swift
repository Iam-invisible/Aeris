import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

struct AssignmentDetail: View {
    let model: BrowserWindowModel
    let file: SpaceFile<StudentPlanner>
    @Binding var assignment: StudentAssignment
    let edit: () -> Void
    let remove: () -> Void
    @State private var collecting = false
    @State private var bibliography = false
    @State private var practicing = false
    @State private var removing: BinderReading?
    @State private var editing: BinderReading?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        if !assignment.course.isEmpty { Text(assignment.course).font(.callout).foregroundStyle(.secondary) }
                        Text(assignment.title).wispTitleFont(23).textSelection(.enabled)
                        if let due = assignment.due {
                            Label("Due \(due.formatted(date: .abbreviated, time: .shortened))", systemImage: "calendar")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Menu {
                        Button("Edit assignment…", action: edit)
                        Button("Remove…", role: .destructive, action: remove)
                    } label: { Image(systemName: "ellipsis.circle") }.fixedSize().accessibilityLabel("Assignment options")
                }
                HStack {
                    Text("Progress")
                    Slider(value: Binding(get: { Double(assignment.percent) }, set: { assignment.percent = Int($0) }),
                           in: 0...100, step: 5).accessibilityLabel("Assignment progress")
                    Text("\(assignment.percent)%").monospacedDigit().frame(width: 42)
                    Button(assignment.percent == 100 ? "Reopen" : "Complete") {
                        assignment.percent = assignment.percent == 100 ? 0 : 100
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack { actions }.fixedSize()
                    VStack(alignment: .leading) { actions }
                }
                Divider()
                Text("Notes").wispTitleFont(16)
                TextEditor(text: $assignment.notes).font(.body).scrollContentBackground(.hidden)
                    .padding(8).frame(minHeight: 96).background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel("Assignment notes")
                HStack {
                    Text("Research binder").wispTitleFont(16)
                    Spacer()
                    Button("Add readings…") { collecting = true }
                }
                if assignment.readings.isEmpty {
                    Text("Add open tabs or saved highlights. Each reading keeps its original source.")
                        .foregroundStyle(.secondary)
                }
                ForEach(assignment.readings) { reading in
                    readingRow(reading)
                    Divider()
                }
            }.padding(22).frame(maxWidth: 800, alignment: .leading).frame(maxWidth: .infinity)
        }
        .wispSheet(isPresented: $collecting) { ReadingPicker(model: model, assignment: $assignment) }
        .wispSheet(isPresented: $bibliography) { BibliographySheet(assignment: assignment, style: model.helpers.citationStyle) }
        .wispSheet(isPresented: $practicing) { ReadingPractice(model: model, assignment: assignment) }
        .wispSheet(item: $editing) { item in
            CitationEditor(reading: item) { source in
                if let index = assignment.readings.firstIndex(where: { $0.id == item.id }) { assignment.readings[index].source = source }
                editing = nil
            }
        }
        .wispSheet(item: $removing) { reading in
            WispDialog("Remove this reading and its quotes?") {
                Button("Cancel") { removing = nil }
                Button("Remove", role: .destructive) {
                    assignment.readings.removeAll { $0.id == reading.id }
                    removing = nil
                }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        if model.isEnabled(.studySessions) {
            Button {
                file.save()
                model.studyAssignment(assignment)
            } label: { Label("Study now", systemImage: "timer") }
            .buttonStyle(.wispPrimary).wispHelp("Open related tabs, start a study block and use Focus and Notes when enabled")
        }
        if model.canQuiz {
            Button("Practice…") { practicing = true }.disabled(assignment.readings.isEmpty)
        }
        if model.helpers.citations {
            Button("Bibliography…") { bibliography = true }.disabled(assignment.readings.isEmpty)
        }
    }

    private func readingRow(_ reading: BinderReading) -> some View {
        let source = reading.source
        let tab = model.store.tabs.first { reading.matches($0.url) }
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Button(source.title.isEmpty ? source.url.absoluteString : source.title) {
                    model.closeAppPage()
                    if let tab { model.select(tab.id) } else { model.open(source.url) }
                }.buttonStyle(.wispLink).lineLimit(2).disabled(!model.boardAllows(source.url))
                Spacer()
                Menu {
                    if model.helpers.citations { Button("Edit citation…") { editing = reading } }
                    Button("Remove reading…", role: .destructive) { removing = reading }
                } label: { Image(systemName: "ellipsis") }.fixedSize().accessibilityLabel("Reading options")
            }
            Text([source.url.host() ?? "", tab == nil ? "Saved" : "Open tab"].joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
            ForEach(reading.quotes, id: \.self) { quote in
                Text(quote).textSelection(.enabled).padding(.leading, 10)
                    .overlay(alignment: .leading) { Capsule().fill(.yellow).frame(width: 3) }
                    .contextMenu {
                        Button("Remove quote", role: .destructive) {
                            if let i = assignment.readings.firstIndex(where: { $0.id == reading.id }) {
                                assignment.readings[i].quotes.removeAll { $0 == quote }
                            }
                        }
                    }
            }
        }
    }
}
