import BrowserCore
import Coursework
import DesignSystem
import Notes
import SwiftUI
import WebKit

/// No background loads. Open pages can supply authors and dates, while sleeping tabs retain their title and link.
struct ReadingPicker: View {
    let model: BrowserWindowModel
    @Binding var assignment: StudentAssignment
    @Environment(\.wispDismiss) private var dismiss
    @State private var tabs = Set<UUID>()
    @State private var quotes = Set<UUID>()
    @State private var task: Task<Void, Never>?

    private var choices: [BrowserTab] { model.store.tabs.filter { $0.url.map(model.boardAllows) == true } }
    private var highlights: [PageHighlights] {
        guard model.helpers.highlights, model.isEnabled(.notes) else { return [] }
        return model.powerTools?.notes.highlightPages.filter { model.boardAllows($0.url) } ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add readings").wispTitleFont(17)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 9) {
                    Text("Open tabs").font(.headline)
                    if choices.isEmpty { Text("Open a website in this Space to add it.").foregroundStyle(.secondary) }
                    ForEach(choices) { tab in
                        Toggle(isOn: marked(tab.id, in: $tabs)) {
                            Text(tab.displayTitle).lineLimit(1)
                        }.toggleStyle(.wispCheckbox)
                    }
                    if !highlights.isEmpty {
                        Divider()
                        Text("Saved highlights").font(.headline)
                        ForEach(highlights) { page in
                            Text(page.title).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                            ForEach(page.highlights) { mark in
                                Toggle(isOn: marked(mark.id, in: $quotes)) {
                                    Text(mark.quote.exact).lineLimit(3)
                                }.toggleStyle(.wispCheckbox)
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(height: 292).disabled(task != nil)
            Text("Quotes and sources are copied into this assignment. Sleeping pages only provide a title and link.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if task != nil { WispThinking("Reading sources…", size: .large) }
                Spacer()
                Button("Cancel") { task?.cancel(); dismiss() }
                Button("Add selected") { collect() }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                    .disabled((tabs.isEmpty && quotes.isEmpty) || task != nil)
            }
        }.padding(20).frame(width: 466)
        .onAppear { tabs = Set(model.store.multiSelectedIDs).intersection(choices.map(\.id)) }
        .onDisappear { task?.cancel() }
    }

    private func marked(_ id: UUID, in ids: Binding<Set<UUID>>) -> Binding<Bool> {
        Binding(get: { ids.wrappedValue.contains(id) }, set: { selected in
            if selected { ids.wrappedValue.insert(id) } else { ids.wrappedValue.remove(id) }
        })
    }

    private func collect() {
        let space = model.spaceID
        let readings = choices.compactMap { tab -> (UUID, URL, String)? in
            guard tabs.contains(tab.id), let url = tab.url else { return nil }
            return (tab.id, url, tab.displayTitle)
        }
        let excerpts = highlights.flatMap { page in
            page.highlights.filter { quotes.contains($0.id) }.map { (page.url, page.title, $0.quote.exact) }
        }
        task = Task {
            var additions: [(CitationSource, String?)] = []
            for (id, url, title) in readings {
                guard !Task.isCancelled, model.spaceID == space else { return }
                let source = await model.binderCitation(url, title: title, tabID: id)
                additions.append((source, nil))
            }
            for (url, title, quote) in excerpts {
                guard !Task.isCancelled, model.spaceID == space else { return }
                let id = model.store.tabs.first { $0.url == url }?.id
                let source = await model.binderCitation(url, title: title, tabID: id)
                additions.append((source, quote))
            }
            guard !Task.isCancelled, model.spaceID == space, model.canUseBoards else { return }
            for (source, quote) in additions where model.boardAllows(source.url) {
                assignment.collect(source, quote: quote, refresh: false)
            }
            dismiss()
        }
    }
}

extension BrowserWindowModel {
    func binderCitation(_ url: URL, title: String, tabID: UUID?) async -> CitationSource {
        if helpers.citations, let tabID, let web = liveWebView(for: tabID), web.url == url,
           let data = await CourseworkPage.metadata(of: web), web.url == url, data.url == url {
            var source = CitationMetadata.source(from: data, accessed: .now)
            // Reopen the chosen tab even when the site advertises a different canonical URL.
            source.url = url
            return source
        }
        return CitationSource(title: title, siteName: url.host(), accessed: .now, url: url)
    }
}
