import BrowserCore
import DesignSystem
import SwiftUI

/// Marks where the underlined idea is (in the window) so its card opens beside it, like `ExplainCardAnchor`. Draws nothing.
struct IdeaCardAnchor: View {
    let model: BrowserWindowModel

    var body: some View {
        GeometryReader { proxy in
            if let card = model.conveniencesIfMade?.ideaCard {
                let origin = proxy.frame(in: .global).origin
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .frame(width: max(card.anchor.width, 1), height: max(card.anchor.height, 1))
                        .wispPopover(isPresented: Binding(get: { model.conveniencesIfMade?.ideaCard?.id == card.id },
                                                          set: { if !$0 { model.closeIdeaCard() } })) {
                            IdeaCardView(model: model, idea: card.idea) { url in
                                model.closeIdeaCard()
                                model.open(url)
                            }
                            .onHover { model.ideaCardHovered($0) }
                        }
                        // After the pop-up, so its anchor is the words alone and not the space around them.
                        .padding(.leading, max(0, card.anchor.minX - origin.x))
                        .padding(.top, max(0, card.anchor.minY - origin.y))
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .id(card.id)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Where you met an idea: its cards, explanations and highlights, newest first.
struct IdeaCardView: View {
    let model: BrowserWindowModel
    let idea: KnownIdea
    let open: (URL) -> Void

    private static let shown = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.name.prefix(1).uppercased() + idea.name.dropFirst())
                    .font(.system(size: 14, weight: .semibold))
                if let met = idea.firstMet {
                    Text("You met this on \(met.formatted(date: .long, time: .omitted))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }
            if model.isEnabled(.quiz), let decks = model.studyTools?.decks,
               StudyConnections.matchingCard(idea, due: decks.due(in: model.spaceID)) != nil {
                InlineReview(model: model, idea: idea)
            } else {
                ForEach(idea.sources.prefix(Self.shown)) { source in
                    IdeaSourceRow(source: source, open: open)
                }
                if idea.sources.count > Self.shown {
                    Text("And \(idea.sources.count - Self.shown) more").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(14)
        .frame(width: 300, alignment: .leading)
    }
}

private struct IdeaSourceRow: View {
    let source: IdeaSource
    let open: (URL) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(source.text)
                    .font(.system(size: 12.5))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = source.url {
                    Button(source.title.isEmpty ? url.host() ?? url.absoluteString : source.title) { open(url) }
                        .buttonStyle(.wispLink)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch source.kind {
        case .card: "rectangle.on.rectangle.angled"
        case .explained: "text.bubble"
        case .highlight: "highlighter"
        }
    }

    private var label: String {
        switch source.kind {
        case .card(_, let isNew):
            isNew ? "Flashcard, not reviewed yet" : source.isDueForReview(at: .now) ? "Flashcard, due for review" : "Flashcard"
        case .explained: "Explained to you"
        case .highlight: "You highlighted"
        }
    }
}

/// "You've met 4 ideas here, 3 are new", then one new idea at a time.
struct IdeaChip: View {
    let model: BrowserWindowModel
    let tabID: UUID
    let page: IdeaPage

    var body: some View {
        let fresh = page.ideas.fresh
        if let step = page.step, fresh.indices.contains(step) {
            HelperChip(symbol: "lightbulb", text: fresh.count == 1 ? "New: \(fresh[step].text)" : "New \(step + 1) of \(fresh.count): \(fresh[step].text)",
                       actionTitle: fresh.count == 1 ? "Show again" : "Next", action: { model.showNextIdea(tabID) },
                       dismissHelp: "Done", dismiss: { model.dismissIdeaOffer(tabID) })
        } else {
            HelperChip(symbol: "lightbulb", text: page.ideas.summary,
                       actionTitle: "Show new", action: { model.showNextIdea(tabID) },
                       dismissHelp: "Not now", dismiss: { model.dismissIdeaOffer(tabID) })
        }
    }
}
