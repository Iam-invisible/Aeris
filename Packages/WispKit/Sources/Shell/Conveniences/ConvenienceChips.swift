import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// The everyday helpers' chips at the bottom of the page in front: "Put back what you typed?", "Continue from 40%",
/// due dates found on the page, and "Copy all text" while text in a picture is selectable. Draws nothing (and
/// makes nothing) until a helper has something to offer.
struct ConvenienceChips: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        if let state = model.conveniencesIfMade {
            let id = tab.id
            if let offer = state.rewindReturn {
                HelperChip(symbol: WispTool.rewind.symbol, text: "Back to \(offer.then.formatted(RewindWording.moment))",
                           actionTitle: "Return to now", action: { model.returnFromRewind() },
                           dismissHelp: "Stay here", dismiss: { model.dismissRewindReturn() })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let offer = state.typedTextOffers[id], offer.url == tab.url {
                HelperChip(symbol: "text.cursor", text: TypedTextDrafts.summary(of: offer.drafts),
                           actionTitle: "Put back", action: { model.restoreTypedText(id) },
                           dismissHelp: "Forget it", dismiss: { model.discardTypedText(id) })
                    .wispHelp(preview(offer.drafts))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let offer = state.readingOffers[id], offer.url == tab.url {
                HelperChip(symbol: "bookmark", text: "You were \(offer.position.percentText) through",
                           actionTitle: "Continue from \(offer.position.percentText)", action: { model.continueReading(id) },
                           dismissHelp: "Not now", dismiss: { model.dismissReadingOffer(id) })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let page = state.ideaPages[id], page.isOffered, page.url == tab.url {
                IdeaChip(model: model, tabID: id, page: page)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let offer = state.dueDateOffers[id], offer.url == tab.url {
                DueDateCard(model: model, tabID: id, items: offer.items)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let text = state.liveText {
                HelperChip(symbol: "text.viewfinder",
                           text: state.liveTextSelectable ? "Select text in the picture" : "Text found: \(preview(text, limit: 60))",
                           actionTitle: "Copy all text", action: {
                               NSPasteboard.general.clearContents()
                               NSPasteboard.general.setString(text, forType: .string)
                               model.showPageToolNote("Copied")
                           }, dismissHelp: "Done", dismiss: { model.closeLiveText() })
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private func preview(_ text: String, limit: Int) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return line.count > limit ? String(line.prefix(limit)) + "…" : line
    }

    private func preview(_ drafts: [TypedTextDraft]) -> String {
        let text = drafts.map(\.text).joined(separator: "\n")
        return text.count > 160 ? String(text.prefix(160)) + "…" : text
    }
}

/// A floating pill with an icon, a message, one action and a close button.
struct HelperChip: View {
    let symbol: String
    let text: String
    let actionTitle: String
    let action: () -> Void
    let dismissHelp: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .opacity(0.7)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
            Button(actionTitle, action: action)
                .buttonStyle(.wispPillAction)
            WispPillCloseButton(help: dismissHelp, action: dismiss)
        }
        .wispPagePill(trailing: 8)
        .accessibilityElement(children: .contain)
    }
}

/// Due dates found on a course page, ready to add to Reminders or Calendar. Untick any you don't want.
private struct DueDateCard: View {
    let model: BrowserWindowModel
    let tabID: UUID
    let items: [DueDateItem]
    @State private var skipped: Set<String> = []

    var body: some View {
        let chosen = items.filter { !skipped.contains($0.id) }
        let target = model.helpers.dueDateTarget
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(items.count == 1 ? "1 due date on this page" : "\(items.count) due dates on this page",
                      systemImage: "calendar.badge.clock")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer(minLength: 12)
                Button { model.dismissDueDates(tabID) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                        .frame(width: 16, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .wispHelp("Not now")
                .accessibilityLabel("Not now")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(items) { item in
                        Toggle(isOn: Binding(get: { !skipped.contains(item.id) },
                                             set: { on in if on { skipped.remove(item.id) } else { skipped.insert(item.id) } })) {
                            HStack(spacing: 8) {
                                Text(item.title).lineLimit(1)
                                Spacer(minLength: 8)
                                Text(dueText(item)).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .font(.system(size: 12))
                        }
                        .toggleStyle(.wispCheckbox)
                    }
                }
            }
            .frame(maxHeight: 150)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(chosen.count == 1 ? "Add to \(target.displayName)" : "Add \(chosen.count) to \(target.displayName)") {
                    model.addDueDates(chosen, from: tabID)
                }
                .buttonStyle(.wispPrimary)
                .disabled(chosen.isEmpty)
            }
        }
        .padding(12)
        .frame(width: 380)
        .wispSurface(cornerRadius: 14)
        .wispShadow(radius: 14, y: 6, opacity: 0.18)
    }

    private func dueText(_ item: DueDateItem) -> String {
        let day = item.due.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return item.hasTime ? day + ", " + item.due.formatted(date: .omitted, time: .shortened) : day
    }
}

/// "Cite this page": the citation in the style you pick, copied in one click.
struct CitationCard: View {
    let model: BrowserWindowModel
    let card: CitationCardState

    var body: some View {
        let text = CitationFormatter.format(card.source, style: card.style)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Cite this page").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 12)
                WispSegmentedPicker(selection: Binding(get: { card.style }, set: { model.setCitationStyle($0) }),
                                    options: CitationStyle.allCases) { $0.displayName }
                    .frame(width: 200)
                    .accessibilityLabel("Style")
            }
            Text(attributed(text))
                .font(.system(size: 13))
                .lineSpacing(3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
            if card.source.authors.isEmpty || card.source.published == nil {
                Text(card.source.authors.isEmpty && card.source.published == nil
                     ? "No author or date found on this page. Check before you hand it in."
                     : card.source.authors.isEmpty ? "No author found on this page. Check before you hand it in."
                     : "No date found on this page. Check before you hand it in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Close") { model.closeCitation() }
                    .buttonStyle(.wispSecondary)
                    .keyboardShortcut(.cancelAction)
                Button("Copy") { model.copyCitation() }
                    .buttonStyle(.wispPrimary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 460)
        .wispSurface(cornerRadius: 16)
        .wispShadow(radius: 18, y: 8, opacity: 0.2)
    }

    private func attributed(_ text: CitationText) -> AttributedString {
        var result = AttributedString()
        for run in text.runs {
            var part = AttributedString(run.text)
            if run.italic { part.inlinePresentationIntent = .emphasized }
            result += part
        }
        return result
    }
}

/// The sidebar's countdown to the next assignment you added (due in the next two weeks).
struct DueDateCountdown: View {
    let model: BrowserWindowModel

    var body: some View {
        if model.helpers.dueDates, !model.isPrivate, let list = Conveniences.shared.dueDates {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if let next = list.next(now: context.date) {
                    Button { if let url = next.url { model.open(url) } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "calendar.badge.clock")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(next.title).lineLimit(1).font(.system(size: 12, weight: .medium))
                                Text("Due " + next.countdown(now: context.date))
                                    .font(.system(size: 11))
                                    .foregroundStyle(next.due.timeIntervalSince(context.date) < 86_400 ? AnyShapeStyle(.orange)
                                                                                                         : AnyShapeStyle(.secondary))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .wispHelp(next.due.formatted(date: .complete, time: next.hasTime ? .shortened : .omitted))
                    .wispContextMenu {
                        Button("Mark as Done") { Conveniences.shared.forgetDueDate(next.id) }
                    }
                }
            }
        }
    }
}
