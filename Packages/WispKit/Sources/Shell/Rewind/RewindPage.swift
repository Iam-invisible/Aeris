import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// Rewind (History ▸ Rewind…): drag the timeline and see your tabs as they were, then take everything back or just the
/// tab you were after. Shown as a page in the browser window (`AppPage`).
struct RewindPage: View {
    let window: BrowserWindowModel
    let actions: RewindActions
    @State private var model = RewindPageModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.marks.count > 1 {
                header
                    .padding(.bottom, 16)
                ScrollView { tabs.padding(.bottom, 16) }
                RewindTimeline(marks: model.marks, index: model.index) { model.select($0) }
                    .padding(.top, 10)
            } else if model.hasLoaded {
                WispEmptyState("Nothing to go back to yet", systemImage: WispTool.rewind.symbol,
                               message: "\(Brand.name) keeps a moment when your tabs change. Come back when you've lost something.")
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: Rewind.shared.revision) { await model.load(now: actions.now()) }
    }

    // MARK: The moment

    private var header: some View {
        HStack(alignment: .bottom, spacing: 10) {
            // The date is the page's title; the page's own name is only a line above it.
            VStack(alignment: .leading, spacing: 3) {
                Text(AppPage.rewind.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(title)
                    .wispTitleFont(28)
                    .monospacedDigit()
                    .lineLimit(1)
                Text(summary)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 16)
            Button("Open in a new window") {
                guard let id = model.mark?.id else { return }
                Task {
                    guard let moment = await Rewind.shared.moment(id, withStates: true) else { return }
                    actions.openBeside(moment)
                }
            }
            .disabled(model.isAtNow || model.isGoingBack)
            Button("Go back") { goBack() }
                .buttonStyle(.wispPrimary)
                .disabled(model.isAtNow || model.isGoingBack)
                .wispHelp("Your tabs become what they were. How they are now is kept, so you can return.")
        }
    }

    private var title: String {
        guard let mark = model.mark else { return "" }
        if model.isAtNow { return "Now" }
        let calendar = Calendar.current
        let time = mark.date.formatted(date: .omitted, time: .shortened)
        return "\(RewindTimeline.dayName(mark.date, calendar: calendar, long: true)), \(time)"
    }

    private var summary: String {
        guard let moment = model.moment else { return " " }
        let tabs = moment.tabs
        let spaces = Set(moment.groups.map(\.space.id)).count
        var text = tabs.count == 1 ? "1 tab" : "\(tabs.count) tabs"
        if spaces > 1 { text += " in \(spaces) Spaces" }
        if model.isAtNow { return text + ". Drag the timeline to go back." }
        let gone = tabs.filter { !model.isOpen($0) }.count
        return text + (gone == 0 ? ", all still open" : ", \(gone) not open now")
    }

    private func goBack() {
        guard let id = model.mark?.id else { return }
        model.isGoingBack = true
        Task {
            await window.rewind(to: id, actions: actions)
            model.isGoingBack = false
        }
    }

    // MARK: Its tabs

    private var tabs: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 420), spacing: 14, alignment: .top)],
                  alignment: .leading, spacing: 14) {
            ForEach(model.moment?.groups ?? []) { group in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        SpaceIconView(group.space.icon, size: 11)
                        Text(group.space.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                        if let number = group.windowNumber {
                            Text("Window \(number)").font(.system(size: 11.5)).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text("\(group.tabs.count)").font(.system(size: 11.5)).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 5)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    ForEach(group.tabs, id: \.id) { tab in
                        RewindTabRow(tab: tab, isOpen: model.isOpen(tab), isNow: model.isAtNow) { reopen(tab, in: group.space) }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.035)))
            }
        }
    }

    /// Opens just this tab, and keeps the page open so you can take several.
    private func reopen(_ tab: TabSnapshot, in space: Space) {
        guard let id = model.mark?.id else { return }
        Task {
            let full = await Rewind.shared.moment(id, withStates: true)?.tabs.first { $0.id == tab.id }
            window.reopen(full ?? tab, inSpace: space.id)
            model.refreshOpenPages(actions.now())
        }
    }
}

/// A tab as it was. One that isn't open now is in full ink and opens with a click; one that is stays quiet.
private struct RewindTabRow: View {
    let tab: TabSnapshot
    let isOpen: Bool
    /// The slider is at now, where every tab is open and none needs saying so.
    let isNow: Bool
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        let isQuiet = isOpen && !isNow
        let name = tab.customTitle ?? (tab.title.isEmpty ? tab.url?.host() ?? "Untitled" : tab.title)
        Button(action: open) {
            HStack(spacing: 8) {
                FaviconView(image: FaviconLoader.shared.cached(host: tab.url?.host()), size: 14)
                    .opacity(isQuiet ? 0.5 : 1)
                Text(name)
                    .font(.system(size: 12.5))
                    .lineLimit(1)
                Spacer(minLength: 6)
                if tab.isPinned { Image(systemName: "pin.fill").font(.system(size: 8.5)).foregroundStyle(.tertiary) }
                if isQuiet {
                    Text("Open").font(.system(size: 11)).foregroundStyle(.secondary)
                } else if hovering, !isOpen {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(isQuiet ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(hovering && !isOpen ? 0.06 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isOpen) // not disabled, which would dim it twice
        .onHover { hovering = $0 }
        .wispHelp(isOpen ? "" : "Open this tab")
        .accessibilityLabel(isOpen ? "\(name), open now" : "Open \(name)")
    }
}
