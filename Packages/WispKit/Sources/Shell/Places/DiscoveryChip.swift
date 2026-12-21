import BrowserCore
import DesignSystem
import SwiftUI

/// The one quiet suggestion over a web page: the right tool for the page ("Watching a lecture? Take notes that
/// jump to the moment."), or else a first-use tip that fits it. At most one at a time, a while after the page
/// settles; it drifts away on its own after a few seconds, and ✕ retires it for good.
///
/// Why: people don't open menus to find tools; they find them when the moment calls for one. The rules for
/// when (cool-downs, three a day, never for a tool you've used) are pure, in `ToolSuggester` and
/// `FirstUseHint`. Nothing runs while idle: one check when the page in front changes or finishes loading.
struct DiscoveryChip: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    @State private var shown: Shown?
    @Environment(\.wispMotion) private var motion

    private enum Shown: Equatable {
        case suggestion(ToolSuggestion)
        case hint(FirstUseHint)

        var id: String {
            switch self {
            case .suggestion(let suggestion): suggestion.id
            case .hint(let hint): hint.id
            }
        }
    }

    private struct Moment: Equatable {
        let tab: UUID
        let url: URL?
        let article: Bool
        let loading: Bool
        let space: UUID
    }

    var body: some View {
        Group {
            if let shown {
                chip(shown)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: Moment(tab: tab.id, url: tab.url, article: tab.isReaderAvailable, loading: tab.isLoading,
                         space: model.spaceID)) {
            if let current = shown, case .suggestion = current { hide() }
            guard !tab.isLoading, !model.isPrivate, tab.url != nil else { return }
            // Let the page settle first, so nothing pops up while it's still drawing.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, model.selectedTab?.id == tab.id else { return }
            let next = pick()
            guard next != shown else { return }
            withMotion(motion) { shown = next }
            guard let next else { return }
            model.recordDiscovery { $0.markShown(next.id, at: .now) }
            try? await Task.sleep(for: .seconds(14))
            if !Task.isCancelled, shown == next { hide() }
        }
    }

    private func pick() -> Shown? {
        let now = Date.now
        if let suggestion = ToolSuggester.suggestion(for: model.pageFacts(for: tab), state: model.discovery,
                                                     enabled: model.isAvailable, now: now, place: model.place) {
            return .suggestion(suggestion)
        }
        if let hint = FirstUseHint.next(state: model.discovery, context: model.hintContext(onStartPage: false), now: now),
           hint != .commandBarTools, hint != .studySession {
            return .hint(hint)
        }
        return nil
    }

    private func hide() {
        withMotion(motion) { shown = nil }
    }

    @ViewBuilder
    private func chip(_ shown: Shown) -> some View {
        switch shown {
        case .suggestion(let suggestion):
            InkChip(text: suggestion.message, actionTitle: suggestion.actionTitle, action: {
                hide()
                model.perform(suggestion.tool)
            }, dismiss: {
                model.recordDiscovery { $0.dismiss(suggestion.id) }
                hide()
            })
        case .hint(let hint):
            InkChip(text: hint.message, actionTitle: nil, action: nil, dismiss: {
                model.recordDiscovery { $0.dismiss(hint.id) }
                hide()
            })
        }
    }
}

/// A small ink pill over the page (`wispPagePill`), with the Aeris wing at its tip.
private struct InkChip: View {
    let text: String
    let actionTitle: String?
    let action: (() -> Void)?
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            WispMark(size: 18, style: .glyph)
                .foregroundStyle(.white.opacity(0.9))
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.wispPillAction)
            }
            WispPillCloseButton(help: "Don't show this again", action: dismiss)
        }
        .wispPagePill(leading: 12, trailing: 8)
        .accessibilityElement(children: .contain)
    }
}
