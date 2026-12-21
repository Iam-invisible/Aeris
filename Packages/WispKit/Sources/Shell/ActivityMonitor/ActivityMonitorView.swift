import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Window ▸ Activity Monitor: which tabs use the most memory and CPU, with Sleep and Close for each. Shown as a
/// page in the browser window (`AppPage`); sampling runs only while a window shows it.
struct ActivityMonitorView: View {
    let model: ActivityMonitorModel

    var body: some View {
        VStack(spacing: 0) {
            if let report = model.report {
                if !report.perTabAvailable {
                    Label("This version of macOS doesn't say how much each tab uses, so only totals are shown.",
                          systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 6)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PerformanceDashboard(model: model)
                        section(tabsTitle(report), rows: report.tabs)
                        section(Brand.name, rows: report.system)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
                }
                WispDivider()
                HStack {
                    Text("\(Brand.name) is using \(ActivityFormat.memory(report.totalMemory))")
                        .font(.callout)
                        .monospacedDigit()
                    Spacer()
                    Button("Sleep Background Tabs") { model.sleepBackground() }
                        .disabled(model.isSleepingTabs || !report.tabs.contains(where: Self.canSleep))
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 440, minHeight: 320)
    }

    private func section(_ title: String, rows: [ActivityRow]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ActivityHeader(title: title)
                .padding(.horizontal, 14)
            WispCard {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    ActivityRowView(model: model, row: row)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                    if index < rows.count - 1 { WispDivider().padding(.leading, 14) }
                }
            }
        }
    }

    private func tabsTitle(_ report: ActivityReport) -> String {
        let asleep = report.tabs.filter { if case .tab(let tab) = $0.kind { tab.isAsleep } else { false } }.count
        let count = report.tabs.count
        let tabs = count == 1 ? "1 tab" : "\(count) tabs"
        return asleep == 0 ? tabs.capitalizedFirst : "\(tabs.capitalizedFirst), \(asleep) asleep"
    }

    static func canSleep(_ row: ActivityRow) -> Bool {
        if case .tab(let tab) = row.kind { return tab.hasPage && !tab.isVisible }
        return false
    }
}

private struct ActivityHeader: View {
    let title: String

    var body: some View {
        WispSectionHeader {
            HStack {
                Text(title)
                Spacer()
                Text("Memory").frame(width: 76, alignment: .trailing)
                Text("CPU").frame(width: 52, alignment: .trailing)
                Color.clear.frame(width: 52)
            }
        }
    }
}

private struct ActivityRowView: View {
    let model: ActivityMonitorModel
    let row: ActivityRow
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1).truncationMode(.tail)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if case .tab(let tab) = row.kind, let pid = tab.pid, let level = model.impact.level(for: pid) {
                Image(systemName: level == .high ? "bolt.trianglebadge.exclamationmark.fill" : "bolt.fill")
                    .foregroundStyle(level == .high ? Color.orange : level == .moderate ? Color.secondary : Color.green)
                    .accessibilityLabel("\(level.rawValue) estimated energy impact")
                    .wispHelp("\(level.rawValue) estimated energy impact · CPU over three samples" +
                              (row.sharedWith > 0 ? " · shared process" : ""))
            }
            Text(memoryText)
                .frame(width: 76, alignment: .trailing)
                .foregroundStyle(row.memory == nil ? .secondary : .primary)
            Text(row.cpuPercent.map(ActivityFormat.cpu) ?? "–")
                .frame(width: 52, alignment: .trailing)
                .foregroundStyle(row.cpuPercent == nil ? .secondary : .primary)
            HStack(spacing: 2) {
                if case .tab(let tab) = row.kind, hovering {
                    if tab.hasPage && !tab.isVisible {
                        IconAction(symbol: "moon.zzz", help: "Sleep tab") { model.sleepTab(tab) }
                    }
                    IconAction(symbol: "xmark", help: "Close tab") { model.closeTab(tab) }
                }
            }
            .frame(width: 52, alignment: .trailing)
        }
        .monospacedDigit()
        .font(.system(size: 12))
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { if case .tab(let tab) = row.kind { model.show(tab) } }
        .wispContextMenu {
            if case .tab(let tab) = row.kind {
                Button("Show Tab") { model.show(tab) }
                Button("Sleep Tab") { model.sleepTab(tab) }.disabled(!tab.hasPage || tab.isVisible)
                Button("Close Tab") { model.closeTab(tab) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch row.kind {
        case .tab(let tab): tab.title.isEmpty ? (tab.host ?? "New tab") : tab.title
        case .browser: "\(Brand.name) app"
        case .networking: "Networking"
        case .gpu: "Graphics"
        case .otherWebContent(let count): count == 1 ? "Other page" : "Other pages (\(count))"
        }
    }

    private var detail: String? {
        switch row.kind {
        case .tab(let tab):
            var parts: [String] = []
            if let host = tab.host, !tab.title.isEmpty { parts.append(host) }
            if tab.isPrivate { parts.append("Private") }
            if row.sharedWith > 0 {
                parts.append(row.sharedWith == 1 ? "Shares memory with 1 tab" : "Shares memory with \(row.sharedWith) tabs")
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        case .browser: return "Windows, sidebar and settings"
        case .networking: return "Downloads and page loading, shared by every tab"
        case .gpu: return "Drawing pages and video, shared by every tab"
        case .otherWebContent: return "Extensions and pages getting ready in the background"
        }
    }

    private var symbol: String {
        switch row.kind {
        case .tab(let tab): tab.isAsleep ? "moon.zzz" : tab.isAudible ? "speaker.wave.2" : "globe"
        case .browser: "macwindow"
        case .networking: "network"
        case .gpu: "cpu"
        case .otherWebContent: "puzzlepiece.extension"
        }
    }

    private var memoryText: String {
        if let memory = row.memory { return ActivityFormat.memory(memory) }
        if case .tab(let tab) = row.kind, tab.isAsleep { return "Asleep" }
        return "–"
    }
}

private struct IconAction: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 20)
        }
        .buttonStyle(.wispText)
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
