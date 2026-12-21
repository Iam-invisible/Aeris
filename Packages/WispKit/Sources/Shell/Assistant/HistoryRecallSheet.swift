import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// A separate explicit search keeps model work off the live history search path.
struct HistoryRecallSheet: View {
    let library: Library
    let settings: SettingsStore
    let open: (URL) -> Void
    @Environment(\.wispDismiss) private var dismiss
    @State private var query = ""
    @State private var request = ""
    @State private var results: [HistoryEntry] = []
    @State private var busy = false
    @State private var issue: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Find a page", systemImage: "clock.arrow.circlepath").wispTitleFont(17)
            HStack {
                TextField("The mechanical hand I saw last Thursday", text: $query)
                Button("Find") { request = query }.keyboardShortcut(.defaultAction).buttonStyle(.wispPrimary)
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || query.count > 500)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(results) { entry in
                        Button { dismiss(); open(entry.url) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(entry.title.isEmpty ? entry.url.host() ?? "Page" : entry.title).lineLimit(1)
                                    Text(entry.url.host() ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(entry.lastVisit.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(height: 234).overlay {
                if busy { WispThinking("Searching history…", size: .large) }
                else if let issue { Text(issue).foregroundStyle(.secondary) }
            }
            HStack {
                Text("Uses the most recent visit to each page. Searches stay on your Mac.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { dismiss() }
            }
        }
        .padding(20).frame(width: 520)
        .task(id: request) {
            guard !request.isEmpty else { return }
            busy = true
            issue = nil
            results = []
            let recall = HistoryRecall(request)
            let related = await ResearchAssistant.relatedTerms(recall.terms)
            guard !Task.isCancelled else { return }
            do {
                let matches = try await library.database?.recall(recall, related: related,
                    includeText: settings.settings.conveniences.pageTextSearch) ?? []
                guard !Task.isCancelled else { return }
                results = matches.filter { !settings.settings.privacy.protects($0.url) }
                if results.isEmpty { issue = "No matches. Try a different description or date." }
            } catch {
                guard !Task.isCancelled else { return }
                issue = "Couldn’t search history."
            }
            busy = false
        }
        .onChange(of: library.historyRevision) { _, _ in request = ""; results = []; busy = false }
    }
}
