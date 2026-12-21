import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowController {
    @objc func openStudentDesk(_ sender: Any?) { model.openBoard(.studentDesk) }
}

extension SpaceBoards {
    static func planner(_ space: UUID) -> SpaceFile<StudentPlanner> {
        file(directory(space).appendingPathComponent("student.json"), initial: StudentPlanner())
    }
}

/// One workspace per Space. Only open the selected tool, especially the PDF readers and idea library.
struct StudentDesk: View {
    enum Section: String, CaseIterable {
        case assignments = "Assignments", map = "Knowledge map", pdf = "PDFs", math = "Equations"
    }

    let model: BrowserWindowModel
    let file: SpaceFile<StudentPlanner>
    @State private var section = Section.assignments
    @State private var expression = "y = x² − 4"
    @State private var papers = PaperPair()

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    WispPageTitle("Student Desk").fixedSize()
                    Spacer()
                    tabs.frame(width: 456)
                }
                HStack {
                    WispPageTitle("Student Desk")
                    Spacer()
                    Picker("Tool", selection: $section) {
                        ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().fixedSize()
                }
            }
            .padding(.leading, 22).padding(.trailing, 54).frame(height: 62)
            Divider()
            if let error = file.error { Text(error).foregroundStyle(.orange).padding(8) }
            Group {
                switch section {
                case .assignments: AssignmentDashboard(model: model, file: file).disabled(!file.valid)
                case .map: KnowledgeMap(model: model)
                case .math: EquationDesk(expression: $expression)
                case .pdf: PDFWorkstation(papers: papers, ocrEnabled: model.helpers.liveText)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if let pending = model.studyIfMade?.unsavedPapers.removeValue(forKey: file.url) {
                papers = pending
                section = .pdf
            }
            takeSelection()
        }
        .onChange(of: model.studyIfMade?.equation) { _, _ in takeSelection() }
        .onDisappear {
            guard file.valid else { return }
            file.save()
            papers.first?.cancel()
            papers.second?.cancel()
            if papers.first?.dirty == true || papers.second?.dirty == true {
                model.study.unsavedPapers[file.url] = papers
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            if file.valid { file.save() }
        }
    }

    private var tabs: some View {
        WispSegmentedPicker(selection: $section, options: Section.allCases) { $0.rawValue }
            .accessibilityLabel("Student tool")
    }

    private func takeSelection() {
        guard let text = model.studyIfMade?.equation else { return }
        expression = text
        section = .math
        model.study.equation = nil
    }
}
