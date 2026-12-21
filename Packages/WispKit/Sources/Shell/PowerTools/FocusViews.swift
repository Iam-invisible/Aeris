import BrowserCore
import DesignSystem
import SwiftUI

/// Focus mode's window: no sidebar or tab bar, just the page, with the time left on a pill floating over its
/// top edge. The page keeps the whole window; the window buttons come back in the top-left corner on hover.
struct FocusLayout: View {
    let model: BrowserWindowModel

    var body: some View {
        HStack(spacing: 8) {
            PageArea(model: model)
                .overlay(alignment: .top) {
                    FocusPill(model: model)
                        .padding(.top, 10)
                }
                .overlay { DiscreetCardOverlay(model: model) }
            if let panel = model.dockedPanel {
                SidePanelView(model: model, panel: panel)
                    .frame(width: 300)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(6)
        .overlay(alignment: .topLeading) { WindowControlsPeek(model: model) }
    }
}

/// "Focusing · 18:42" with a way out.
struct FocusPill: View {
    let model: BrowserWindowModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.fill").font(.system(size: 10, weight: .semibold)).opacity(0.7)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(label(at: context.date)).font(.system(size: 12.5, weight: .medium)).monospacedDigit()
            }
            Button("End") { model.toggleFocus() }
                .buttonStyle(.wispPillAction)
                .wispHelp(model.settings.shortcuts.hint("End focus", for: .focus))
        }
        .wispPagePill(leading: 13, trailing: 6, height: 32)
        .accessibilityElement(children: .combine)
    }

    private func label(at date: Date) -> String {
        guard let remaining = model.powerTools?.focus?.remaining(at: date) else { return "Focusing" }
        return "Focusing · \(FocusSession.countdownText(remaining))"
    }
}
