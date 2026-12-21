import BrowserCore
import DesignSystem
import SwiftUI

/// Keep the source number attached to its actual tab, even if the sidebar was reordered while reading.
struct ResearchResults: View {
    let model: BrowserWindowModel
    let request: ResearchRequest
    let sources: [ResearchRequest.Source]
    let brief: ResearchBrief
    @Environment(\.wispDismiss) private var dismiss
    @State private var expanded: Int?

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    Text(brief.question).font(.headline)
                    ForEach(brief.findings) { finding in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(finding.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            HStack {
                                ForEach(finding.numbers, id: \.self) { number in
                                    Button("[\(number)]") {
                                        expanded = number
                                        reader.scrollTo(number, anchor: .top)
                                    }.buttonStyle(.wispLink).wispHelp(sources[number - 1].title)
                                }
                            }
                        }
                    }
                    WispDivider()
                    Text("Sources").font(.headline)
                    ForEach(Array(sources.enumerated()), id: \.element.id) { i, source in
                        sourceRow(source, i + 1).id(i + 1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 340)
        }
    }

    private func sourceRow(_ source: ResearchRequest.Source, _ number: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if brief.recommendation == number { Label("Suggested pick", systemImage: "sparkles").font(.caption).foregroundStyle(.tint) }
            HStack {
                Button {
                    expanded = expanded == number ? nil : number
                } label: {
                    Label("[\(number)] \(source.title)", systemImage: expanded == number ? "chevron.down" : "chevron.right")
                        .lineLimit(1)
                }.buttonStyle(.plain)
                Spacer()
                if request.tabs && request.current(source, in: model) {
                    Button("Show tab") {
                        guard request.current(source, in: model) else { return }
                        dismiss()
                        model.select(source.id)
                    }
                    if model.assistantMode(.tabActions) != .off {
                        Button {
                            guard request.current(source, in: model), model.assistantMode(.tabActions) != .off else { return }
                            model.togglePin(source.id)
                        } label: {
                            Text(model.store.tab(source.id)?.isPinned == true ? "Unpin" : "Pin")
                                .fixedSize().frame(minWidth: 38)
                        }.fixedSize()
                    }
                }
            }.controlSize(.small)
            if expanded == number {
                Text(brief.pages[number - 1].text).font(.callout).foregroundStyle(.secondary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
