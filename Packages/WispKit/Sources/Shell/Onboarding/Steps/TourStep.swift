import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ Tour: the handful of shortcuts and gestures that make the browser click.
struct TourStep: View {
    private struct Tip: Identifiable {
        let keys: String
        let title: String
        let detail: String
        var id: String { title }
    }

    let shortcuts: ShortcutMap

    private var tips: [Tip] {
        func keys(_ action: ShortcutAction, _ fallback: String) -> String { shortcuts.keys(for: action) ?? fallback }
        let favorites = shortcuts.keys(for: .addToFavorites).map { "\($0) adds the page to your favorites instead." }
            ?? "Bookmarks ▸ Add to Favorites adds it to your favorites instead."
        let lastTab = shortcuts.preset.ctrlTabBehavior == .recentlyUsed
            ? Tip(keys: "⌃⇥", title: "Last tab", detail: "Jump back to the tab you just used. Hold ⌃ to see recent tabs.")
            : Tip(keys: "⌃⇥", title: "Next tab", detail: "Go to the next tab. Settings ▸ Tabs can make it go back to your last tab.")
        return [
            Tip(keys: keys(.newTab, "File menu"), title: "New tab", detail: "Opens the command bar. Type a site, a search, or the name of an open tab."),
            Tip(keys: keys(.openLocation, "File menu"), title: "Go anywhere", detail: "Edit the current address or search from where you are."),
            lastTab,
            Tip(keys: keys(.toggleSidebar, "View menu"), title: "Hide the sidebar", detail: "More room for the page. Press it again to bring it back."),
            Tip(keys: "⌃1–9", title: "Switch Spaces", detail: "Or swipe with two fingers on the sidebar."),
            Tip(keys: "⇧ click", title: "Peek at a link", detail: "Opens it on top of the page without leaving where you are."),
            Tip(keys: keys(.bookmark, "Bookmarks menu"), title: "Bookmark", detail: favorites),
            Tip(keys: keys(.reopenClosedTab, "File menu"), title: "Reopen a closed tab", detail: "Closed something by accident? It's right back."),
        ]
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 18, alignment: .topLeading),
                            GridItem(.flexible(), alignment: .topLeading)],
                  alignment: .leading, spacing: 16) {
            ForEach(tips) { tip in
                HStack(alignment: .top, spacing: 10) {
                    Text(tip.keys)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 7)
                        .frame(width: 64, height: 24)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.08)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.title).font(.system(size: 13, weight: .semibold))
                        Text(tip.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
