import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// Spaces ▸ Compare Tabs: pick two to four tabs (products, places, plans) and the on-device model lays them out
/// side by side. Only the pages' titles and text are used, on your Mac; nothing changes in your tabs.
struct CompareTabsSheet: View {
    let model: BrowserWindowModel
    @State private var picked: [UUID] = []
    @State private var table: ComparisonTable?
    @State private var problem: String?
    @State private var isComparing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Compare tabs", systemImage: "tablecells").wispTitleFont(15)
                Spacer()
                Button("Ask across tabs…") { model.researchTabs(selecting: picked) }
                    .disabled(isComparing)
            }
            if let table {
                tableView(table)
            } else if isComparing {
                WispThinking("Reading \(picked.count) pages…", size: .large)
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                chooser
            }
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.secondary)
            }
            HStack {
                Text("Only the pages' text is used, on your Mac.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if let table {
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(table.markdown, forType: .string)
                    }
                    Button("Done") { model.showsCompareTabs = false }
                        .buttonStyle(.wispPrimary)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Cancel") { model.showsCompareTabs = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Compare") { Task { await compare() } }
                        .buttonStyle(.wispPrimary)
                        .keyboardShortcut(.defaultAction)
                        .disabled(picked.count < ComparisonTable.minTabs || isComparing)
                }
            }
        }
        .padding(20)
        .frame(width: table == nil ? 460 : 720)
        .frame(minHeight: 280)
        .onAppear(perform: preselect)
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pick \(ComparisonTable.minTabs) to \(ComparisonTable.maxTabs) tabs").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.compareCandidates) { tab in
                        let awake = model.liveWebView(for: tab.id) != nil
                        Toggle(isOn: Binding(get: { picked.contains(tab.id) }, set: { on in toggle(tab.id, on) })) {
                            HStack(spacing: 6) {
                                Text(tab.displayTitle).lineLimit(1)
                                if !awake { Text("asleep").font(.caption).foregroundStyle(.tertiary) }
                            }
                        }
                        .toggleStyle(.wispCheckbox)
                        .disabled(!picked.contains(tab.id) && picked.count >= ComparisonTable.maxTabs)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
        }
    }

    private func tableView(_ table: ComparisonTable) -> some View {
        ScrollView([.vertical, .horizontal]) {
            if table.rows.isEmpty {
                Text("These pages don't have much in common to compare.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 9) {
                    GridRow {
                        Text("")
                        ForEach(Array(table.columns.enumerated()), id: \.offset) { _, title in
                            Text(title).font(.callout.weight(.semibold)).lineLimit(2).frame(width: 150, alignment: .leading)
                        }
                    }
                    WispDivider().gridCellUnsizedAxes(.horizontal)
                    // Row by row, each value a moment after the one before, like a breeze across the table.
                    ForEach(Array(table.rows.enumerated()), id: \.element.id) { rowIndex, row in
                        GridRow(alignment: .firstTextBaseline) {
                            BreezeText(row.label, animatesOnAppear: true, delay: Double(rowIndex) * 0.09)
                                .font(.callout).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                            ForEach(Array(row.values.enumerated()), id: \.offset) { column, value in
                                BreezeText(value, animatesOnAppear: true,
                                           delay: Double(rowIndex) * 0.09 + Double(column + 1) * 0.05)
                                    .font(.callout).textSelection(.enabled).frame(width: 150, alignment: .leading)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(maxHeight: 420)
    }

    private func toggle(_ id: UUID, _ on: Bool) {
        if on, !picked.contains(id), picked.count < ComparisonTable.maxTabs { picked.append(id) }
        if !on { picked.removeAll { $0 == id } }
    }

    /// Starts with the selected tab and the split pane beside it, when they're pages.
    private func preselect() {
        guard picked.isEmpty else { return }
        let candidates = Set(model.compareCandidates.map(\.id))
        let marked = model.store.multiSelectedIDs.filter { candidates.contains($0) }
        if !marked.isEmpty {
            picked = Array(marked.prefix(ComparisonTable.maxTabs))
            return
        }
        var ids: [UUID] = []
        if let selected = model.selectedTab?.id, candidates.contains(selected) { ids.append(selected) }
        if let split = model.store.selectedSplit {
            for id in [split.left, split.right] where candidates.contains(id) && !ids.contains(id) { ids.append(id) }
        }
        picked = ids
    }

    private func compare() async {
        guard AssistantAvailability.status.isAvailable else {
            problem = AssistantAvailability.status.message
            return
        }
        problem = nil
        isComparing = true
        defer { isComparing = false }
        var pages: [PageText] = []
        for id in picked {
            guard let webView = model.liveWebView(for: id), !model.isProtected(webView.url),
                  let page = await PageReader.read(webView), !model.isProtected(page.url) else { continue }
            pages.append(page)
        }
        pages.removeAll { model.isProtected($0.url) }
        guard pages.count >= ComparisonTable.minTabs else {
            problem = "Couldn't read enough of those pages. Open sleeping tabs once, then try again."
            return
        }
        do {
            table = try await TabComparer.compare(pages)
        } catch {
            problem = TabComparer.message(for: error)
        }
    }
}

extension BrowserWindowModel {
    /// This Space's web pages, in sidebar order, for Compare Tabs.
    var compareCandidates: [BrowserTab] {
        store.tabs.filter { !isProtected($0.url) && ["http", "https"].contains($0.url?.scheme?.lowercased()) }
    }
}
