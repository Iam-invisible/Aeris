import BrowserCore
import DesignSystem
import SwiftUI

/// The four tab layouts as small pictures of a window. Used by setup and Settings ▸ Appearance, so choosing
/// a layout is choosing what you see, not reading a label.
struct LayoutPicker: View {
    @Binding var selection: TabLayout
    var theme: WispTheme = .standard
    var cardWidth: CGFloat = 112

    var body: some View {
        HStack(spacing: 12) {
            ForEach(TabLayout.allCases) { layout in
                Button { selection = layout } label: {
                    VStack(spacing: 6) {
                        LayoutPreview(layout: layout, theme: theme)
                            .frame(width: cardWidth, height: cardWidth * 0.66)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(selection == layout ? theme.accent : Color.primary.opacity(0.12),
                                              lineWidth: selection == layout ? 2.5 : 1))
                        Text(layout.shortName)
                            .font(.system(size: 11, weight: selection == layout ? .semibold : .regular))
                            .foregroundStyle(selection == layout ? Color.primary : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layout.displayName)
                .accessibilityAddTraits(selection == layout ? [.isSelected] : [])
            }
        }
    }
}

extension TabLayout {
    /// For captions under the pictures.
    var shortName: String {
        switch self {
        case .sidebarLeft: "Sidebar, left"
        case .sidebarRight: "Sidebar, right"
        case .compactTop: "Tabs on top"
        case .compactBottom: "Tabs at bottom"
        }
    }
}

/// A browser window in miniature with tabs where `layout` puts them.
struct LayoutPreview: View {
    let layout: TabLayout
    var theme: WispTheme = .standard

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                theme.swatch
                if layout.isSidebar {
                    HStack(spacing: 3) {
                        if layout == .sidebarLeft { sidebar(height: size.height) }
                        page
                        if layout == .sidebarRight { sidebar(height: size.height) }
                    }
                    .padding(4)
                } else {
                    VStack(spacing: 3) {
                        if layout == .compactTop { tabStrip }
                        page
                        if layout == .compactBottom { tabStrip }
                    }
                    .padding(4)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private func sidebar(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(Color.white.opacity(0.55)).frame(height: 5)
            ForEach(0..<5, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(index == 1 ? 0.65 : 0.3))
                    .frame(height: 5)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .frame(width: 26)
    }

    private var tabStrip: some View {
        HStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.white.opacity(index == 0 ? 0.65 : 0.3))
            }
        }
        .frame(height: 7)
    }

    private var page: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(nsColor: .textBackgroundColor).opacity(0.95))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(Color.primary.opacity(0.18)).frame(width: 30, height: 4)
                    Capsule().fill(Color.primary.opacity(0.1)).frame(width: 44, height: 3)
                    Capsule().fill(Color.primary.opacity(0.1)).frame(width: 38, height: 3)
                }
                .padding(6)
            }
    }
}
