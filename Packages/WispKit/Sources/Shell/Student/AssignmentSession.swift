import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowModel {
    /// Resume an existing block without resetting its timer. Respect each of the user's tool switches.
    func studyAssignment(_ assignment: StudentAssignment) {
        guard canUseBoards, isEnabled(.studySessions), let tools = studyTools else { return }
        closeAppPage()
        var ids: [UUID] = []
        for reading in assignment.readings where boardAllows(reading.source.url) {
            let url = reading.source.url
            let tab = store.tabs.first { reading.matches($0.url) } ?? openNewTab(url: url, select: false)
            ids.append(tab.id)
        }
        if let first = ids.first { select(first) }
        if tools.session == nil { tools.start() }
        else if tools.session?.isPaused == true { tools.resume() }
        if isEnabled(.focus), !isFocusing { toggleFocus() }
        if isEnabled(.notes) {
            study.assignmentID = assignment.id
            if sidePanel != .notes { toggleSidePanel(.notes) }
        }
    }
}

/// The same note as the assignment dashboard. Provide reading shortcuts even while Focus hides the sidebar.
struct AssignmentNotes: View {
    let model: BrowserWindowModel
    let file: SpaceFile<StudentPlanner>
    let item: StudentAssignment

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(item.title) {
                    file.value.selected = item.id
                    file.save()
                    model.openBoard(.studentDesk)
                }.lineLimit(1).buttonStyle(.wispLink)
                Spacer()
                Button("Site notes") { model.study.assignmentID = nil }.controlSize(.small)
            }
            if !item.readings.isEmpty {
                Menu("Readings") {
                    ForEach(item.readings) { reading in
                        Button(reading.source.title) {
                            let url = reading.source.url
                            guard model.boardAllows(url) else { return }
                            if let tab = model.store.tabs.first(where: { reading.matches($0.url) }) { model.select(tab.id) }
                            else { model.open(url) }
                        }
                    }
                }
            }
            if let tools = model.studyTools, let session = tools.session {
                HStack {
                    TimelineView(.periodic(from: .now, by: 1)) { time in
                        Text(session.label(at: time.date)).font(.caption).monospacedDigit()
                    }
                    Spacer()
                    Button("End study") { tools.end() }.controlSize(.small)
                }
            }
            if let error = file.error { Text(error).font(.caption).foregroundStyle(.orange) }
            TextEditor(text: file.assignment(item).notes)
                .font(.body).scrollContentBackground(.hidden).padding(8)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel("Assignment notes")
        }
        .padding(12)
        .onDisappear { if file.valid { file.save() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            if file.valid { file.save() }
        }
    }
}
