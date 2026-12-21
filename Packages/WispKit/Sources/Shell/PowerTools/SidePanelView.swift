import BrowserCore
import DesignSystem
import SwiftUI

/// The panel beside the page: notes, the boost editor or the assistant, with a header to close it.
struct SidePanelView: View {
    let model: BrowserWindowModel
    let panel: SidePanel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(panel.title, systemImage: panel.feature.systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if panel.canBeDiscreet {
                    IconButton("pip.enter", help: "Make it small and see-through", size: 24) { model.setDiscreet(true) }
                }
                IconButton("xmark", help: "Close", size: 24) { model.closeSidePanel() }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            WispDivider()
            switch panel {
            case .notes: if let tools = model.powerTools { NotesPanel(model: model, tools: tools) }
            case .boost: if let tools = model.powerTools { BoostPanel(model: model, tools: tools) }
            case .assistant: AssistantPanelHost(model: model)
            case .study: if let tools = model.powerTools { StudyPanel(model: model, study: tools.study) }
            case .lecture: if let tools = model.powerTools { LecturePanel(model: model, tools: tools) }
            }
        }
        .frame(maxHeight: .infinity)
        .wispSurface(cornerRadius: 10)
    }
}

extension SidePanel {
    var title: String {
        switch self {
        case .notes: "Notes"
        case .boost: "Boost"
        case .assistant: "Assistant"
        case .study: "Study"
        case .lecture: "Lecture notes"
        }
    }
}
