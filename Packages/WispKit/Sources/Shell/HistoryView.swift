import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// ⌘Y: every visited page, grouped by day, with search. Shown as a page in the browser window (`AppPage`).
struct HistoryView: View {
    let library: Library
    let settings: SettingsStore
    let open: (URL) -> Void
    let clear: () -> Void
    var allowsRecall = false
    @State private var recalling = false
    @State private var query = ""
    @State private var cleansSoul = false
    @State private var entries: [HistoryEntry] = []
    @State private var selection = Set<HistoryEntry.ID>()
    /// Pages whose words match the search ("Where did I read that?").
    @State private var pageMatches: [PageTextMatch] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                AppPageSearchField(prompt: "Search history", text: $query)
                if allowsRecall {
                    Button("Describe…") { recalling = true }.buttonStyle(.wispText)
                }
                Button("Clean your soul…") { cleansSoul = true }
                    .buttonStyle(.wispText)
                    .wispHelp("Swap the sites you pick for wholesome pages, and keep the rest")
                Button("Clear history…", action: clear)
                    .buttonStyle(.wispText)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            if entries.isEmpty && pageMatches.isEmpty {
                if query.isEmpty {
                    WispEmptyState("No history yet", systemImage: "clock", message: "Pages you visit will show up here.")
                } else {
                    WispEmptyState("No matches", systemImage: "clock", message: "Try different words.")
                }
            } else {
                List(selection: $selection) {
                    if !pageMatches.isEmpty {
                        Section {
                            ForEach(pageMatches) { match in
                                PageMatchRow(match: match) { open(match.url) }
                            }
                        } header: {
                            WispSectionHeader("Found in pages you read")
                        }
                    }
                    ForEach(groups, id: \.day) { group in
                        Section {
                            ForEach(group.entries) { entry in
                                HistoryRow(entry: entry).tag(entry.id)
                                    .wispContextMenu { menu(for: entry.id) }
                            }
                        } header: {
                            WispSectionHeader(group.title)
                        }
                    }
                }
                // Double-click opens; the right-click menu is Wisp's, on each row.
                .contextMenu(forSelectionType: HistoryEntry.ID.self) { _ in
                    EmptyView()
                } primaryAction: { ids in
                    openSelected(ids)
                }
                .onDeleteCommand { delete(selection) }
                // A List keeps macOS's multi-select, arrow keys and Delete; its look is Wisp's (no gray
                // background, the brand accent for the selection, Wisp section headers).
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .alternatingRowBackgrounds(.disabled)
            }
        }
        .task(id: TaskKey(query: query, revision: library.historyRevision)) { await reload() }
        .onChange(of: allowsRecall) { _, allowed in if !allowed { recalling = false } }
        .wispSheet(isPresented: $recalling) {
            HistoryRecallSheet(library: library, settings: settings, open: open)
        }
        .wispSheet(isPresented: $cleansSoul) { CleanSoulSheet(library: library, settings: settings) }
    }

    private struct TaskKey: Equatable {
        var query: String
        var revision: Int
    }

    private func reload() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            entries = await library.recentHistory(limit: 1000)
            pageMatches = []
        } else {
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            entries = await library.searchHistoryList(trimmed)
                .sorted { $0.lastVisit > $1.lastVisit }
            pageMatches = trimmed.count >= 3 ? ((try? await library.database?.searchPageText(trimmed, limit: 5)) ?? []) : []
        }
    }

    private var groups: [(day: Date, title: String, entries: [HistoryEntry])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.lastVisit) }
        return grouped.keys.sorted(by: >).map { day in
            let title: String
            if calendar.isDateInToday(day) {
                title = "Today"
            } else if calendar.isDateInYesterday(day) {
                title = "Yesterday"
            } else {
                title = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
            }
            return (day, title, grouped[day]!.sorted { $0.lastVisit > $1.lastVisit })
        }
    }

    /// The right-click menu for a row: it acts on the whole selection when the row is part of it.
    private func menu(for id: HistoryEntry.ID) -> [WispMenuItem] {
        let ids = selection.contains(id) ? selection : [id]
        return [
            .action("Open") { openSelected(ids) },
            .action("Copy Link") { copy(ids) },
            .separator,
            .action("Delete", isDestructive: true) { delete(ids) },
        ]
    }

    private func openSelected(_ ids: Set<HistoryEntry.ID>) {
        for entry in entries where ids.contains(entry.id) { open(entry.url) }
    }

    private func copy(_ ids: Set<HistoryEntry.ID>) {
        let urls = entries.filter { ids.contains($0.id) }.map(\.url.absoluteString)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.joined(separator: "\n"), forType: .string)
    }

    private func delete(_ ids: Set<HistoryEntry.ID>) {
        entries.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        Task { await library.deleteHistory(ids: Array(ids)) }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        HStack(spacing: 10) {
            FaviconView(image: FaviconLoader.shared.cached(host: entry.url.host()), size: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.displayTitle).lineLimit(1)
                Text(URLInputResolver.normalizedKey(entry.url)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(entry.lastVisit.formatted(date: .omitted, time: .shortened))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// A page whose words matched the search, with the matching words in bold.
private struct PageMatchRow: View {
    let match: PageTextMatch
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(alignment: .top, spacing: 10) {
                FaviconView(image: FaviconLoader.shared.cached(host: match.url.host()), size: 16)
                VStack(alignment: .leading, spacing: 2) {
                    Text(match.title.isEmpty ? URLInputResolver.normalizedKey(match.url) : match.title).lineLimit(1)
                    Text(snippet).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Text(match.indexed.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var snippet: AttributedString {
        var result = AttributedString()
        for part in match.snippetParts {
            var piece = AttributedString(part.text)
            if part.isMatch { piece.inlinePresentationIntent = .stronglyEmphasized }
            result += piece
        }
        return result
    }
}

/// "Clear History…" confirmation with a time range, like Safari's.
@MainActor
enum ClearHistoryPrompt {
    /// `cleansSoul`: fill what's cleared with wholesome pages ("Clean your soul", `CleanupSettings.cleansSoul`).
    static func run(library: Library, window: NSWindow?, cleansSoul: Bool = false) {
        let ranges: [(String, Date?)] = [
            ("The last hour", Date.now.addingTimeInterval(-3600)),
            ("Today", Calendar.current.startOfDay(for: .now)),
            ("Today and yesterday", Calendar.current.date(byAdding: .day, value: -1,
                                                          to: Calendar.current.startOfDay(for: .now))),
            ("All history", nil),
        ]
        let soulNote = cleansSoul ? " Clean your soul is on, so wholesome pages fill the gap." : ""
        var alert = WispAlert("Clear history?",
                              message: "This removes visited pages from \(Brand.name)'s history and the command bar. Cookies and website data are not affected.\(soulNote)",
                              actions: [.init("Cancel", role: .cancel), .init("Clear History", role: .destructive)])
        alert.choices = (ranges.map(\.0), 3)
        WispAlertCenter.run(alert, in: window) { response in
            guard response.action == 1, ranges.indices.contains(response.choice) else { return }
            let since = ranges[response.choice].1
            Task {
                if cleansSoul { await library.clearHistoryCleaningSoul(since: since) } else { await library.clearHistory(since: since) }
            }
        }
    }
}
