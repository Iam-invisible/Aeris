import SwiftUI

// Wisp's forms and lists: sections as soft rounded cards with small uppercase headers, rows split by faint rules,
// and list rows with a quiet hover and selection. `.formStyle(.wisp)` turns any `Form` (Settings' panes, a
// sheet's fields) into this without changing the rows inside it.

/// A `Form` as Wisp's settings page: a scrolling column of section cards. Each `Section`'s header sits above its
/// card in small capitals, its rows inside, its footer below in a secondary line.
public struct WispFormStyle: FormStyle {
    let scrolls: Bool

    /// `scrolls: false` for a form inside something that already scrolls or is sized to fit (a sheet).
    public init(scrolls: Bool = true) {
        self.scrolls = scrolls
    }

    public func makeBody(configuration: Configuration) -> some View {
        let column = VStack(alignment: .leading, spacing: 22) {
            ForEach(sections: configuration.content) { section in
                WispFormSection(header: section.header, footer: section.footer, rows: section.content)
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .buttonStyle(.wispSecondary)
        if scrolls {
            ScrollView {
                column
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
            }
        } else {
            column
        }
    }
}

public extension FormStyle where Self == WispFormStyle {
    /// Wisp's sectioned cards. The default for every `Form` under `.wispControls()`.
    static var wisp: WispFormStyle { WispFormStyle() }
    /// The same, without its own scroll view.
    static var wispInline: WispFormStyle { WispFormStyle(scrolls: false) }
}

/// One section of a Wisp form: header, a card of rows, footer. Under `wispFormFooters == .info` (Settings) the
/// footer moves into an ⓘ beside the header.
struct WispFormSection: View {
    let header: SubviewsCollection
    let footer: SubviewsCollection
    let rows: SubviewsCollection
    @Environment(\.wispFormFooters) private var footers

    private var footerAsInfo: Bool { footers == .info && !footer.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !header.isEmpty || footerAsInfo {
                HStack(spacing: 4) {
                    if !header.isEmpty {
                        WispSectionHeader { header }
                    }
                    if footerAsInfo {
                        WispInfoButton(header.isEmpty ? "More info" : "About this section") {
                            VStack(alignment: .leading, spacing: 6) { footer }
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
            if !rows.isEmpty {
                WispCard {
                    ForEach(rows.indices, id: \.self) { index in
                        rows[index]
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .frame(minHeight: 38)
                        if index != rows.indices.last {
                            WispDivider().padding(.leading, 14)
                        }
                    }
                }
            }
            if !footer.isEmpty, !footerAsInfo {
                VStack(alignment: .leading, spacing: 4) { footer }
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
        .font(.system(size: 13))
    }
}

/// A soft rounded card that groups rows (a form section, a list).
public struct WispCard<Content: View>: View {
    let padding: CGFloat
    let content: Content
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    public init(padding: CGFloat = 0, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(sage ? AnyShapeStyle(WispSage.card(scheme)) : AnyShapeStyle(Color.primary.opacity(0.035))))
            .overlay(shape.strokeBorder(sage ? WispSage.edge(scheme) : Color.primary.opacity(0.07)))
    }
}

/// A small uppercase section title, like the sidebar's "PLACE · NAME".
public struct WispSectionHeader<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .font(.system(size: 10.5, weight: .semibold))
            .textCase(.uppercase)
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

public extension WispSectionHeader where Content == Text {
    init(_ title: String) {
        self.init { Text(title) }
    }
}

/// `LabeledContent` as a Wisp row: the label (title, and a secondary line if it has a second view) on the leading
/// side, the content on the trailing side.
public struct WispLabeledContentStyle: LabeledContentStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            WispLabelStack { configuration.label }
            Spacer(minLength: 8)
            configuration.content
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

public extension LabeledContentStyle where Self == WispLabeledContentStyle {
    static var wisp: WispLabeledContentStyle { WispLabeledContentStyle() }
}

/// `DisclosureGroup` as Wisp's: the label with a small chevron that turns, the content sliding in under it (the
/// motion setting applies).
public struct WispDisclosureGroupStyle: DisclosureGroupStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispDisclosure(configuration: configuration)
    }
}

private struct WispDisclosure: View {
    let configuration: DisclosureGroupStyleConfiguration
    @Environment(\.wispMotion) private var motion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withMotion(motion) { configuration.isExpanded.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                    configuration.label
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .overlay(WispFocusRing(RoundedRectangle(cornerRadius: 6, style: .continuous)))
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded {
                configuration.content
                    .transition(.opacity.combined(with: .offset(y: -4)))
            }
        }
    }
}

public extension DisclosureGroupStyle where Self == WispDisclosureGroupStyle {
    static var wisp: WispDisclosureGroupStyle { WispDisclosureGroupStyle() }
}

/// A row in one of Wisp's lists (history, archived tabs, passwords, extensions): an optional leading view, a
/// title and a secondary line, and trailing accessories. A soft highlight under the pointer and when selected.
public struct WispListRow<Leading: View, Trailing: View>: View {
    let title: String
    let subtitle: String?
    let isSelected: Bool
    let leading: Leading
    let trailing: Trailing
    @State private var hovering = false

    public init(_ title: String, subtitle: String? = nil, isSelected: Bool = false,
                @ViewBuilder leading: () -> Leading = { EmptyView() },
                @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.isSelected = isSelected
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13))
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 34)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(isSelected ? AnyShapeStyle(TintShapeStyle.tint.opacity(0.14))
                             : AnyShapeStyle(Color.primary.opacity(hovering ? 0.045 : 0))))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
