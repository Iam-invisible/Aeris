import BrowserCore
import DesignSystem
import SwiftUI

/// "Who's tracking this page" in the Shields panel: the companies whose requests Shields blocked on this page,
/// most first, with what they do. Built from the tab's blocked sites only when the panel is open.
struct TrackersList: View {
    let tab: BrowserTab
    @State private var showsAll = false

    /// Rows shown before "Show more", and at most after it (the panel is a popover, so it doesn't scroll).
    private static let collapsedCount = 4
    private static let expandedCount = 10

    var body: some View {
        let companies = tab.trackers.companies(pageSite: tab.url?.host().map(LoginSite.site(forHost:)))
        if !companies.isEmpty {
            WispDivider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Who's tracking this page")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                let shown = Array(companies.prefix(showsAll ? Self.expandedCount : Self.collapsedCount))
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(shown) { row($0) }
                }
                if showsAll, companies.count > shown.count {
                    let rest = companies.dropFirst(shown.count)
                    let count = rest.reduce(0) { $0 + $1.count }
                    Text("And \(rest.count) more, \(count.formatted()) blocked")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                if companies.count > Self.collapsedCount {
                    Button(showsAll ? "Show fewer" : "Show \(min(companies.count, Self.expandedCount) - Self.collapsedCount) more") {
                        showsAll.toggle()
                    }
                    .buttonStyle(.wispText)
                    .font(.system(size: 12))
                }
            }
        }
    }

    private func row(_ company: TrackerSummary) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(company.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(company.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 8)
            Text(company.count.formatted())
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .wispHelp(company.isKnownCompany ? company.sites.joined(separator: ", ") : company.name)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(company.name), \(company.detail), \(company.count) blocked")
    }
}
