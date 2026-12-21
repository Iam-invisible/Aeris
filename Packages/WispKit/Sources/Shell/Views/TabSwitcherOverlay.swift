import BrowserCore
import DesignSystem
import SwiftUI

/// Shown while Control is held after Control-Tab: recently used tabs, with the one you'll land on highlighted.
struct TabSwitcherOverlay: View {
    let model: BrowserWindowModel
    let switcher: TabSwitcherState

    var body: some View {
        let visible = Array(switcher.order.prefix(10).enumerated())
        VStack(alignment: .leading, spacing: 2) {
            Text("Recent tabs")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            ForEach(visible, id: \.element) { index, id in
                if let tab = model.store.tab(id) {
                    HStack(spacing: 10) {
                        FaviconView(image: tab.favicon, size: 16)
                        Text(tab.displayTitle).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer()
                        if let host = tab.displayHost {
                            Text(host).font(.system(size: 11)).lineLimit(1)
                                .foregroundStyle(index == switcher.index ? AnyShapeStyle(.white.opacity(0.8)) : AnyShapeStyle(.tertiary))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .foregroundStyle(index == switcher.index ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .background {
                        if index == switcher.index {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.tint)
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(width: 440)
        .wispSurface(cornerRadius: 16)
        .wispShadow(radius: 30, y: 12, opacity: 0.25)
    }
}
