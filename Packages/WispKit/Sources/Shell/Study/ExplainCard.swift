import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Marks where the selection is (in the window) so the Explain simply card opens beside it, as a Wisp pop-up.
/// Put once on the window's root, inside its pop-up host. Draws nothing.
struct ExplainCardAnchor: View {
    let model: BrowserWindowModel

    var body: some View {
        GeometryReader { proxy in
            if let state = model.studyIfMade, let card = state.explain {
                let origin = proxy.frame(in: .global).origin
                // Without a selection box (asked from the assistant panel), under the top of the page.
                let rect = card.anchor ?? CGRect(x: proxy.size.width / 2 + origin.x, y: 70 + origin.y, width: 1, height: 1)
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: max(rect.width, 1), height: max(rect.height, 1))
                        .padding(.leading, max(0, rect.minX - origin.x))
                        .padding(.top, max(0, rect.minY - origin.y))
                        .wispPopover(isPresented: Binding(get: { state.explain?.id == card.id },
                                                          set: { if !$0 { model.closeExplanation() } })) {
                            ExplainCardView(model: model, state: state)
                        }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The card: the passage in plainer words, its hard terms, and a way to go simpler still.
struct ExplainCardView: View {
    let model: BrowserWindowModel
    let state: StudyWindowState
    @State private var copied = false

    var body: some View {
        if let card = state.explain {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble").foregroundStyle(.tint)
                    Text(card.level == .simple ? "Explained simply" : "Explained even more simply")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer(minLength: 8)
                    IconButton("xmark", help: "Close", size: 22) { model.closeExplanation() }
                }
                Text(ExplainSelection.preview(card.passage))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let problem = card.problem {
                    Label(problem, systemImage: "exclamationmark.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if card.result.text.isEmpty {
                    WispThinking("Explaining")
                        .padding(.vertical, 6)
                } else {
                    Text(card.result.text)
                        .font(.system(size: 13.5))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if !card.result.terms.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Key terms")
                            .font(.system(size: 10.5, weight: .semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.tertiary)
                        ForEach(card.result.terms) { term in
                            (Text(term.term).fontWeight(.semibold) + Text("  " + term.meaning).foregroundColor(.secondary))
                                .font(.system(size: 12.5))
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .transition(.opacity)
                }
                if !card.isWorking, card.problem == nil {
                    HStack(spacing: 14) {
                        if card.level.next != nil {
                            Button("Simpler") { model.explainSimpler() }.buttonStyle(.wispText)
                        }
                        Button(copied ? "Copied" : "Copy") { copy(card) }.buttonStyle(.wispText)
                        if model.canQuiz, !card.result.terms.isEmpty {
                            Button("Save terms as cards") { saveTerms(card) }.buttonStyle(.wispText)
                        }
                    }
                    .font(.system(size: 12))
                }
                Text("From Apple Intelligence on your Mac. It can be wrong.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(width: 330, alignment: .leading)
            .animation(model.motion.animation, value: card.result.terms.count)
        }
    }

    private func copy(_ card: ExplainState) {
        var text = card.result.text
        if !card.result.terms.isEmpty {
            text += "\n\n" + card.result.terms.map { "\($0.term): \($0.meaning)" }.joined(separator: "\n")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
    }

    private func saveTerms(_ card: ExplainState) {
        let items = card.result.terms.map { StudyItemDraft(question: "What does “\($0.term)” mean?", answer: $0.meaning) }
        let study = model.study
        study.source = (card.pageTitle ?? "", model.selectedTab?.url)
        model.saveToDeck(items)
    }
}
