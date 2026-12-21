import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// History ▸ Clean Up: clear cache, cookies, site data, history and the downloads list, with how much there is of
/// each. Shown as a page in the browser window (`AppPage.cleaner`).
///
/// Why this look: one big number in the brand type over faint wind lines, then plain check rows in ink. Cleaning
/// blows the lines away and the number turns into what was freed. No colors: the size is the thing to see.
struct CleanerView: View {
    let model: CleanerModel
    let window: () -> NSWindow?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Clean up")
                        .wispTitleFont(20)
                        .accessibilityAddTraits(.isHeader)
                    Text("Clear out what \(Brand.name) keeps as you browse.")
                        .font(.wispTagline(13))
                        .foregroundStyle(.secondary)
                }
                CleanerHero(model: model)
                VStack(alignment: .leading, spacing: 7) {
                    WispSectionHeader("How far back").padding(.horizontal, 14)
                    WispSegmentedPicker(selection: Binding(get: { model.picks.range }, set: model.setRange),
                                        options: CleanupRange.allCases, title: \.title)
                }
                VStack(alignment: .leading, spacing: 7) {
                    WispSectionHeader("What to clean").padding(.horizontal, 14)
                    WispCard {
                        ForEach(Array(CleanupItem.allCases.enumerated()), id: \.element) { index, item in
                            CleanerItemRow(item: item, amount: model.estimate[item], isPicked: model.isPicked(item),
                                           isMeasured: model.hasMeasured) { model.toggle(item) }
                            if index < CleanupItem.allCases.count - 1 { WispDivider().padding(.leading, 44) }
                        }
                    }
                }
                WispCard {
                    Toggle(isOn: Binding(get: { model.picks.keepsFavorites }, set: model.setKeepsFavorites)) {
                        Text("Keep me signed in to my favorites")
                        Text(keepDetail)
                    }
                    .toggleStyle(.wisp)
                    .padding(14)
                    .opacity(model.keepingApplies ? 1 : 0.5)
                    .disabled(!model.keepingApplies)
                    WispDivider().padding(.leading, 14)
                    Toggle(isOn: Binding(get: { model.picks.cleansSoul }, set: model.setCleansSoul)) {
                        Text("Clean your soul")
                        Text("Fill cleared history with wholesome pages, at the same times, so it doesn't look wiped")
                    }
                    .toggleStyle(.wisp)
                    .padding(14)
                    .opacity(model.isPicked(.history) ? 1 : 0.5)
                    .disabled(!model.isPicked(.history))
                }
                footer
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 18)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.automatic)
        .task { await model.pageOpened() }
    }

    private var keepDetail: String {
        switch model.favoriteCount {
        case 0: "Add favorites to keep their sites signed in"
        case 1: "Cookies and site data for 1 favorite site stay"
        case let count: "Cookies and site data for \(count) favorite sites stay"
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Private windows keep nothing, so there's nothing to clean there.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                Task { await model.clean(in: window()) }
            } label: {
                HStack(spacing: 8) {
                    if model.isCleaning {
                        WispSpinner().controlSize(.small).tint(WispPalette.paper)
                        Text("Cleaning…")
                    } else {
                        Text(model.buttonTitle)
                    }
                }
                .monospacedDigit()
            }
            .buttonStyle(WispPrimaryButtonStyle())
            .opacity(model.canClean || model.isCleaning ? 1 : 0.4)
            .disabled(!model.canClean)
        }
        .padding(.top, 2)
    }
}

/// The big number over faint wind lines, and a bar of what takes the room. After a clean the lines blow off to the
/// right and fade, like a gust went through.
private struct CleanerHero: View {
    let model: CleanerModel
    @State private var gust = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let summary = model.summary
        VStack(alignment: .leading, spacing: 4) {
            if model.hasMeasured {
                BreezeText(summary.headline)
                    .wispDisplayFont(40)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(summary.caption)
                    .font(.wispTagline(14))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                CleanerShareBar(estimate: model.estimate, picked: model.picks.items)
                    .padding(.top, 12)
                    .opacity(model.outcome == nil ? 1 : 0)
            } else {
                HStack(spacing: 10) {
                    WispSpinner()
                    Text("Measuring…").font(.wispTagline(15)).foregroundStyle(.secondary)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background {
            WispStreamlines(tint: WispPalette.line, count: 9, strength: 0.9)
                .mask(LinearGradient(colors: [.clear, .black, .black], startPoint: .leading, endPoint: .trailing))
                .offset(x: gust ? 90 : 0)
                .opacity(gust ? 0.2 : 1)
        }
        .background(shape.fill(Color.primary.opacity(0.035)))
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.07)))
        .accessibilityElement(children: .combine)
        .onChange(of: model.outcome) { _, outcome in
            guard outcome != nil else {
                withMotion(motion) { gust = false }
                return
            }
            gust = false
            guard motion.allowsAmbientMotion else { return }
            withExpressiveMotion(motion) { gust = true }
        }
    }
}

/// A thin bar split by size: cache, site data and cookies, the picked ones in ink and the rest faint.
private struct CleanerShareBar: View {
    let estimate: CleanupEstimate
    let picked: Set<CleanupItem>
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shares = estimate.shares()
        if !shares.isEmpty {
            GeometryReader { geo in
                let gaps = CGFloat(shares.count - 1) * 2
                HStack(spacing: 2) {
                    ForEach(Array(shares.enumerated()), id: \.element.item) { index, share in
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(fill(share.item, rank: index))
                            .frame(width: max(3, (geo.size.width - gaps) * share.fraction))
                            .wispHelp("\(share.item.title) · \(estimate[share.item].map { CleanupEstimate.detail(for: share.item, $0) } ?? "")")
                    }
                }
            }
            .frame(height: 6)
            .animation(motion.animation, value: picked)
            .accessibilityHidden(true)
        }
    }

    /// Ink for what will be cleaned, a step lighter for each smaller piece so they read apart; faint otherwise.
    private func fill(_ item: CleanupItem, rank: Int) -> Color {
        guard picked.contains(item) else { return Color.primary.opacity(0.1) }
        return WispPalette.ink.opacity(max(0.35, 0.85 - Double(rank) * 0.22))
    }
}

/// One thing to clean: a check box, its icon and words, and how much there is.
private struct CleanerItemRow: View {
    let item: CleanupItem
    let amount: CleanupEstimate.Amount?
    let isPicked: Bool
    let isMeasured: Bool
    let toggle: () -> Void
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        Button { withMotion(motion) { toggle() } } label: {
            HStack(spacing: 12) {
                WispCheckbox(isOn: isPicked, hovering: hovering)
                Image(systemName: item.symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(size: 13, weight: .medium))
                    Text(item.subtitle).font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Group {
                    if isMeasured, let amount {
                        Text(CleanupEstimate.detail(for: item, amount))
                    } else {
                        WispSpinner().controlSize(.mini)
                    }
                }
                .font(.system(size: 12.5, weight: isPicked ? .medium : .regular))
                .monospacedDigit()
                .foregroundStyle(isPicked ? Color.primary : Color.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
            .background(Color.primary.opacity(hovering ? 0.03 : 0))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? [.isSelected] : [])
        .accessibilityHint(isPicked ? "Will be cleaned" : "Won't be cleaned")
    }
}
