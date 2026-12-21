import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Peek: a link shown in a floating card over the page it came from. Click outside or press Escape to
/// close it, or keep it as a tab.
struct PeekOverlay: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.18)
                    .contentShape(Rectangle())
                    .onTapGesture { model.closePeek() }
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        MarkedTabIcon(tab: tab, size: 14)
                        Text(tab.displayHost ?? tab.displayTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if tab.isLoading { ProgressView().controlSize(.mini) }
                        Spacer()
                        Button {
                            model.openPeekAsTab()
                        } label: {
                            HStack(spacing: 6) {
                                Label("Open as tab", systemImage: "arrow.up.left.and.arrow.down.right")
                                Text("⌘↩").foregroundStyle(.tertiary)
                            }
                            .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.wispText)
                        .wispHelp("Keep this page as a tab, without loading it again (⌘↩)")
                        IconButton("xmark", help: "Close (Esc)", size: 22) { model.closePeek() }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    WebContainer(resolve: { model.peekWebView }, takesFocus: true)
                        .padding([.horizontal, .bottom], 6)
                }
                .frame(width: proxy.size.width * 0.85, height: proxy.size.height * 0.85)
                .wispSurface(cornerRadius: 16)
                .wispShadow(radius: 30, y: 12, opacity: 0.3)
            }
        }
    }
}

/// Every tab in the Space as a grid of thumbnails (⇧⌘\). Type to filter, arrows to move, Return to open.
struct TabOverviewOverlay: View {
    let model: BrowserWindowModel
    @State private var highlighted = 0
    private static let columns = 4

    var body: some View {
        let tabs = model.overviewTabs
        let current = tabs.isEmpty ? 0 : min(highlighted, tabs.count - 1)
        ZStack {
            Color.black.opacity(0.25)
                .contentShape(Rectangle())
                .onTapGesture { model.closeOverview() }
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    CommandTextField(
                        text: model.overviewQuery,
                        placeholder: "Search titles, addresses and loaded pages",
                        fontSize: 15,
                        onChange: { text, _ in
                            model.overviewMatches.removeAll()
                            model.overviewQuery = text
                            highlighted = 0
                        },
                        onMove: { delta in move(delta * Self.columns, count: tabs.count) },
                        onSubmit: { _ in
                            if tabs.indices.contains(current) { model.selectFromOverview(tabs[current].id) }
                        },
                        onCancel: { model.closeOverview() }
                    )
                    if model.searchingContents { ProgressView().controlSize(.small) }
                    Text(tabs.count == 1 ? "1 tab" : "\(tabs.count) tabs")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .task(id: model.overviewQuery) { await model.searchTabContents() }
                .frame(maxWidth: 520)
                .wispSurface(cornerRadius: 12)

                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: Self.columns),
                              spacing: 16) {
                        ForEach(Array(tabs.enumerated()), id: \.element.id) { index, tab in
                            OverviewCard(tab: tab, thumbnail: model.overviewThumbnails[tab.id],
                                         isSelected: tab.id == model.store.selectedID, isHighlighted: index == current,
                                         close: { model.close(tab.id) })
                                .onTapGesture { model.selectFromOverview(tab.id) }
                                .onHover { if $0 { highlighted = index } }
                        }
                    }
                    .padding(4)
                }
                .scrollIndicators(.hidden)
                if tabs.isEmpty {
                    Text(model.searchingContents ? "Searching page text…" : "No tabs match").foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 48)
            .padding(.top, 56)
            .padding(.bottom, 28)
        }
    }

    private func move(_ delta: Int, count: Int) {
        guard count > 0 else { return }
        highlighted = max(0, min(count - 1, highlighted + delta))
    }
}

private struct OverviewCard: View {
    let tab: BrowserTab
    let thumbnail: NSImage?
    let isSelected: Bool
    let isHighlighted: Bool
    let close: () -> Void
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.background.secondary)
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .clipped()
                } else {
                    MarkedTabIcon(tab: tab, size: 28).opacity(0.7)
                }
            }
            .aspectRatio(16 / 10, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isHighlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator),
                                  lineWidth: isHighlighted ? 2.5 : 0.5)
            }
            .overlay(alignment: .topTrailing) {
                if isHovering {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .wispHelp("Close tab")
                    .padding(6)
                }
            }
            HStack(spacing: 6) {
                MarkedTabIcon(tab: tab, size: 14)
                Text(tab.displayTitle)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                if tab.isPinned {
                    Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isHighlighted ? AnyShapeStyle(.thinMaterial) : AnyShapeStyle(.clear))
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
    }
}

/// Tabs closed by auto-archive (History ▸ Archived Tabs…): search them and bring one back. Shown as a page in
/// the browser window (`AppPage`).
struct ArchivedTabsPage: View {
    let model: BrowserWindowModel
    let archive: TabArchiveStore
    @State private var query = ""

    var body: some View {
        let entries = archive.archive.matching(query)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                AppPageSearchField(prompt: "Search archived tabs", text: $query)
                Button("Clear all", role: .destructive) { archive.removeAll() }
                    .buttonStyle(.wispText)
                    .disabled(archive.archive.entries.isEmpty)
            }
            Text("Tabs you haven't used in a while close by themselves. They stay here for 30 days.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if entries.isEmpty {
                if query.isEmpty {
                    WispEmptyState("Nothing archived yet", systemImage: "archivebox")
                } else {
                    WispEmptyState("No matches", systemImage: "archivebox", message: "Try different words.")
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(entries) { entry in
                            WispListRow(entry.title, subtitle: entry.url.host() ?? entry.url.absoluteString) {
                                EmptyView()
                            } trailing: {
                                Text(entry.archivedAt, format: .relative(presentation: .named))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                                Button("Reopen") { model.reopenArchived(entry) }
                                    .controlSize(.small)
                                Button {
                                    archive.remove(entry.id)
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .buttonStyle(.wispText)
                                .wispHelp("Remove from list")
                                .accessibilityLabel("Remove \(entry.title) from list")
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
