import AppKit
import BrowserCore
import DesignSystem
import Notes
import SwiftUI

/// Notes ▸ Highlights: everything you've highlighted, grouped by page, newest page first. Click a page to open it
/// (its highlights are drawn again); right-click to copy or delete.
struct HighlightsList: View {
    let model: BrowserWindowModel
    let notes: NotesStore

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(notes.highlightPages) { page in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { open(page) } label: {
                            Text(page.title.isEmpty ? page.url.absoluteString : page.title)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                        .wispHelp(page.url.absoluteString)
                        ForEach(page.highlights) { highlight in
                            Text(highlight.quote.exact)
                                .font(.system(size: 12.5))
                                .fixedSize(horizontal: false, vertical: true)
                                // No .textSelection: on macOS it replaces this row's menu with the text menu.
                                .padding(.leading, 9)
                                .overlay(alignment: .leading) {
                                    Capsule().fill(Color.yellow.opacity(0.75)).frame(width: 3)
                                }
                                .wispContextMenu {
                                    Button("Copy") { copy(highlight.quote.exact) }
                                    Button("Delete Highlight", role: .destructive) {
                                        model.deleteHighlight(highlight.id, page: page.page)
                                    }
                                }
                        }
                    }
                    .wispContextMenu {
                        Button("Copy as Markdown") { copy(page.markdown) }
                        Button("Delete All Highlights on This Page", role: .destructive) {
                            for highlight in page.highlights { model.deleteHighlight(highlight.id, page: page.page) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func open(_ page: PageHighlights) {
        if let url = model.selectedTab?.url, PageKey.key(for: url) == page.page { return }
        model.open(page.url)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        model.showPageToolNote("Copied")
    }
}
