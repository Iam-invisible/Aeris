import BrowserCore
import SwiftUI

/// Wrap adjacent same-site entries together without changing the tab store or dragging behavior.
struct TabIslands<Row: View>: View {
    let store: TabStore
    let pinned: Bool
    let enabled: Bool
    var horizontal = false
    @ViewBuilder let row: (TabListItem) -> Row

    var body: some View {
        let items = store.listItems(pinned: pinned)
        if enabled && items.count > 1 {
            let urls = Dictionary(uniqueKeysWithValues: store.tabs.compactMap { tab in tab.url.map { (tab.id, $0) } })
            ForEach(TabIsland.group(items, urls: urls)) { island in
                if island.items.count == 1 {
                    row(island.items[0])
                } else {
                    let stack = horizontal ? AnyLayout(HStackLayout(spacing: 3)) : AnyLayout(VStackLayout(spacing: 2))
                    stack { ForEach(island.items) { row($0) } }
                        .padding(horizontal ? .horizontal : .vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 11).fill(Color.accentColor.opacity(0.075)))
                        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.primary.opacity(0.06))
                            .allowsHitTesting(false))
                }
            }
        } else {
            ForEach(items) { row($0) }
        }
    }
}
