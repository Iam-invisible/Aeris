import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

enum EverydaySheet: Identifiable {
    case mark(UUID), calculator, menu, downloads(URL?)
    var id: String { String(describing: self) }
}

struct EverydayPanel: View {
    let model: BrowserWindowModel
    let sheet: EverydaySheet
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.isLockedOut, model.panicCover == nil {
                switch sheet {
                case .mark(let id):
                    if let tab = model.store.tab(id) { MarkEditor(model: model, tab: tab) }
                case .calculator: CalculatorView(model: model)
                case .menu: PageMenuOptions(settings: model.settings)
                case .downloads(let url): DownloadScheduleView(model: model, url: url)
                }
            }
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20).frame(width: 440)
    }
}

struct MarkedTabIcon: View {
    let tab: BrowserTab
    let size: CGFloat

    static func tint(_ name: String) -> Color {
        switch name {
        case "Red": .red
        case "Orange": .orange
        case "Yellow": .yellow
        case "Green": .green
        case "Blue": .blue
        case "Purple": .purple
        case "Pink": .pink
        default: .clear
        }
    }

    var body: some View {
        if tab.mark == nil {
            FaviconView(image: tab.favicon, size: size)
        } else {
            marked
        }
    }

    private var marked: some View {
        Group {
            if let mark = tab.mark, !mark.icon.isEmpty {
                Text(mark.icon).font(.system(size: size * 0.88)).lineLimit(1)
            } else {
                FaviconView(image: tab.favicon, size: size)
            }
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: 5).fill(Self.tint(tab.mark?.color ?? "").opacity(0.15)).padding(-3))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Self.tint(tab.mark?.color ?? ""), lineWidth: 1.6).padding(-3))
    }
}

private struct MarkEditor: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    private func update(_ icon: String, _ color: String) {
        tab.mark = icon.isEmpty && color.isEmpty ? nil : TabMark(icon: icon, color: color)
        model.sessionChanged()
    }

    var body: some View {
        HStack(spacing: 12) {
            MarkedTabIcon(tab: tab, size: 24)
            Text(tab.displayTitle).wispTitleFont(16).lineLimit(1)
        }
        HStack {
            ForEach(["⭐️", "📚", "🌿", "🎧", "🧪", "💡", "🛠️", "🎯"], id: \.self) { symbol in
                Button(symbol) { update(symbol, tab.mark?.color ?? "") }.buttonStyle(.plain).font(.title2)
            }
            TextField("Icon", text: Binding(get: { tab.mark?.icon ?? "" }, set: { update(String($0.suffix(1)), tab.mark?.color ?? "") }))
                .textFieldStyle(.roundedBorder).frame(width: 53).help("Type any letter or emoji")
        }
        HStack(spacing: 14) {
            ForEach(TabMark.colors, id: \.self) { color in
                Button { update(tab.mark?.icon ?? "", color) } label: {
                    Circle().fill(MarkedTabIcon.tint(color)).frame(width: 24, height: 24)
                        .overlay { if color == tab.mark?.color { Image(systemName: "checkmark").foregroundStyle(.white) } }
                }.buttonStyle(.plain).accessibilityLabel(color)
            }
            Spacer()
            Button("Reset") { update("", "") }
        }
    }
}

private struct CalculatorView: View {
    let model: BrowserWindowModel
    @State private var input = ""
    @FocusState private var focused: Bool

    var body: some View {
        Label("Calculator", systemImage: "plus.forwardslash.minus").wispTitleFont(17)
        TextField("Try (45 + 15) × 3 or sqrt(81)", text: $input)
            .textFieldStyle(.roundedBorder).font(.title3.monospacedDigit())
            .focused($focused).onAppear { focused = true }.onSubmit { accept() }
        HStack {
            Text(Calculation(input)?.answer ?? (input.isEmpty ? "0" : "Check the expression"))
                .font(.title2.monospacedDigit()).textSelection(.enabled)
            Spacer()
            Button("Copy result") { accept() }.disabled(Calculation(input) == nil)
        }
        Divider()
        HStack {
            Text("History in this window").foregroundStyle(.secondary)
            Spacer()
            Button("Clear") { model.calculations = [] }.disabled(model.calculations.isEmpty)
        }
        if model.calculations.isEmpty {
            Text("Press Return to save and copy. Type = in the address bar for quick math or recent results.").foregroundStyle(.secondary)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.calculations) { entry in
                        Button { input = entry.expression; focused = true } label: {
                            HStack { Text(entry.expression).lineLimit(1); Spacer(); Text(entry.answer).monospacedDigit() }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(height: min(190, CGFloat(model.calculations.count * 32)))
        }
    }

    private func accept() {
        guard let result = Calculation(input) else { return }
        model.calculations = result.remembering(in: model.calculations)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(result.answer, forType: .string)
    }
}

struct ReadingEstimate: View {
    let tab: BrowserTab

    var body: some View {
        if tab.isReaderAvailable, let minutes = tab.readingMinutes {
            Text("\(minutes) min").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1).help("Estimated reading time")
        }
    }
}
