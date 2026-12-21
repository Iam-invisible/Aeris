import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Keep the queue sorted by deadline while editing the selected task by identity, never by its position.
struct AssignmentDashboard: View {
    let model: BrowserWindowModel
    let file: SpaceFile<StudentPlanner>
    @State private var draft: StudentAssignment?
    @State private var deleting = false

    private var rows: [StudentAssignment] { StudentAssignment.dashboard(file.value.assignments) }
    private var current: StudentAssignment? { rows.first { $0.id == file.value.selected } ?? rows.first }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 715
            HStack(spacing: 0) {
                if !compact {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Coursework").wispTitleFont(16)
                            Spacer()
                            create
                        }
                        Text("\(rows.filter { $0.percent < 100 }.count) open · \(rows.filter { $0.percent == 100 }.count) completed")
                            .font(.caption).foregroundStyle(.secondary)
                        ScrollView {
                            LazyVStack(spacing: 6) {
                                ForEach(rows) { item in assignmentRow(item) }
                            }
                        }
                        importDates
                    }
                    .padding(15).frame(width: 228)
                    .background(Color.primary.opacity(0.025))
                    Divider()
                }
                VStack(spacing: 0) {
                    if compact {
                        HStack {
                            Menu(current?.title ?? "Assignments") {
                                ForEach(rows) { item in Button(item.title) { choose(item.id) } }
                            }
                            importDates
                            create
                        }.padding(12)
                    }
                    if let item = current {
                        AssignmentDetail(model: model, file: file, assignment: file.assignment(item),
                                         edit: { draft = item }, remove: { deleting = true })
                            .id(item.id)
                    } else {
                        VStack(spacing: 15) {
                            Image(systemName: "books.vertical").font(.system(size: 38)).foregroundStyle(.tint)
                            Text("Start an assignment").wispTitleFont(22)
                            Text("Keep your readings, highlights, notes and deadlines together in this Space.")
                                .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 320)
                            Button("New assignment") { draft = StudentAssignment(title: "") }.buttonStyle(.wispPrimary)
                        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .wispSheet(item: $draft) { item in
            AssignmentEditor(item: item) { updated in
                if let i = file.value.assignments.firstIndex(where: { $0.id == updated.id }) {
                    file.value.assignments[i].title = updated.title
                    file.value.assignments[i].course = updated.course
                    file.value.assignments[i].due = updated.due
                } else { file.value.add(updated) }
                file.save()
                draft = nil
            }
        }
        .wispConfirm("Remove this assignment?", isPresented: $deleting,
                     message: "Its binder and notes will also be removed. Original highlights stay in Notes.",
                     confirm: "Remove", destructive: true) {
            guard let id = current?.id else { return }
            file.value.remove(id)
            file.save()
        }
    }

    private var create: some View {
        Button { draft = StudentAssignment(title: "") } label: { Image(systemName: "plus") }
            .accessibilityLabel("New assignment").wispHelp("New assignment")
    }

    @ViewBuilder private var importDates: some View {
        if model.helpers.dueDates {
            let dates = deadlines
            Menu("Import deadline") {
                if dates.isEmpty { Text("No new dates found") }
                ForEach(dates) { item in
                    Button("\(item.title) · \(item.due.formatted(date: .abbreviated, time: .omitted))") {
                        var task = StudentAssignment(title: item.title, due: item.due)
                        if let url = item.url, model.boardAllows(url) {
                            task.collect(CitationSource(title: item.title, siteName: url.host(), accessed: .now, url: url))
                        }
                        draft = task
                    }
                }
            }.wispHelp("Use dates found on course pages or added to your calendar")
        }
    }

    private var deadlines: [DueDateItem] {
        var entries = Conveniences.shared.dueDates?.items ?? []
        for tab in model.store.tabs {
            if let offer = model.conveniencesIfMade?.dueDateOffers[tab.id], offer.url == tab.url { entries += offer.items }
        }
        var seen = Set<String>()
        return entries.filter { item in
            item.due >= Calendar.current.startOfDay(for: .now) && seen.insert(item.id).inserted &&
                (item.url.map(model.boardAllows) ?? true) &&
                !file.value.assignments.contains { $0.title == item.title && $0.due == item.due }
        }.sorted { $0.due < $1.due }
    }

    private func choose(_ id: UUID) { file.value.selected = id; file.save() }

    private func assignmentRow(_ item: StudentAssignment) -> some View {
        Button { choose(item.id) } label: {
            VStack(alignment: .leading, spacing: 7) {
                if !item.course.isEmpty { Text(item.course).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                Text(item.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                HStack {
                    if let due = item.due {
                        Text(due.formatted(date: .abbreviated, time: .omitted))
                            .foregroundStyle(due < .now && item.percent < 100 ? Color.orange : .secondary)
                    } else { Text("No deadline").foregroundStyle(.secondary) }
                    Spacer()
                    Text(item.percent == 100 ? "Done" : "\(item.percent)%").monospacedDigit()
                }.font(.caption)
                ProgressView(value: Double(item.percent), total: 100).controlSize(.small)
            }
            .padding(11).background(Color.accentColor.opacity(current?.id == item.id ? 0.13 : 0),
                                    in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

extension SpaceFile where Value == StudentPlanner {
    func assignment(_ item: StudentAssignment) -> Binding<StudentAssignment> {
        Binding(get: { self.value.assignments.first { $0.id == item.id } ?? item }, set: { new in
            guard self.valid, let i = self.value.assignments.firstIndex(where: { $0.id == item.id }) else { return }
            self.value.assignments[i] = new
            self.saveSoon()
        })
    }
}

private struct AssignmentEditor: View {
    @State var item: StudentAssignment
    let save: (StudentAssignment) -> Void
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Assignment").wispTitleFont(17)
            TextField("Assignment name", text: $item.title)
            TextField("Course (optional)", text: $item.course)
            Toggle("Deadline", isOn: Binding(get: { item.due != nil }, set: { item.due = $0 ? .now.addingTimeInterval(86400) : nil }))
                .toggleStyle(.wispCheckbox)
            if item.due != nil {
                DatePicker("Due", selection: Binding(get: { item.due ?? .now }, set: { item.due = $0 }))
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(item)
                }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                    .disabled(item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(20).frame(width: 370)
    }
}
