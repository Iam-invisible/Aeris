import BrowserCore
import DesignSystem
import SwiftUI

/// Small entry points above the Space's tabs. Reading the shelf waits until the sidebar appears.
struct BoardShortcuts: View {
    let model: BrowserWindowModel
    let space: UUID
    @State private var file: SpaceFile<[LiveTab]>?
    @State private var expanded = true

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Button { model.openBoard(.canvas) } label: { Label("Canvas", systemImage: "square.on.square") }
                if model.isEnabled(.notes) {
                    Button { model.toggleSidePanel(.notes) } label: { Image(systemName: "note.text").frame(width: 22, height: 20) }
                        .noteDropTarget(model)
                        .accessibilityLabel("Notes").wispHelp("Notes · Drop text here to save it")
                }
                Spacer(minLength: 0)
                if let file, !file.value.isEmpty {
                    Button { withMotion(model.motion) { expanded.toggle() } } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    }
                    .accessibilityLabel(expanded ? "Collapse Live Tabs" : "Expand Live Tabs")
                    .wispHelp(expanded ? "Collapse Live Tabs" : "Expand Live Tabs")
                }
                Button { model.openBoard(.liveTabs) } label: { Label("Live", systemImage: "waveform") }
                    .accessibilityLabel("Manage Live Tabs").wispHelp("Manage Live Tabs")
                Button { model.pickLiveTab() } label: { Image(systemName: "plus.circle") }
                    .disabled(!model.canPickLiveTab)
                    .accessibilityLabel("Pin a Live Tab").wispHelp("Pin text from this page as a Live Tab")
            }
            .buttonStyle(.plain).font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary).padding(.horizontal, 8).padding(.vertical, 5)
            if expanded, let file, !file.value.isEmpty {
                LiveTabsView(model: model, file: file, sidebar: true)
            }
        }
        .task(id: space) {
            let path = SpaceBoards.directory(space).appendingPathComponent("live.json").path
            let exists = await Task.detached(priority: .utility) { FileManager.default.fileExists(atPath: path) }.value
            if exists, !Task.isCancelled { file = SpaceBoards.live(space) }
        }
        .onReceive(NotificationCenter.default.publisher(for: SpaceBoards.pinned)) { event in
            if event.object as? UUID == space {
                file = SpaceBoards.live(space)
                expanded = true
            }
        }
    }
}

/// A visible shelf samples open pages without waking sleeping tabs. Only one check per Space runs at a time.
struct LiveTabsView: View {
    let model: BrowserWindowModel
    let file: SpaceFile<[LiveTab]>
    let sidebar: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !sidebar {
                HStack {
                    Text("Pin text from a page with View › Pin Live Tab. Open pages update every few seconds. Closed pages refresh about every five minutes while shown.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if model.assistantMode(.compareTabs) != .off, !file.value.isEmpty {
                        Button { model.researchLiveTabs(file.value) } label: { Label("Ask", systemImage: "sparkles") }
                            .wispHelp("Ask about saved readings")
                    }
                    Button("Pin from page") {
                        model.closeAppPage()
                        model.pickLiveTab()
                    }
                    .disabled(model.selectedTab?.url.map(model.boardAllows) != true)
                }
                .padding(.bottom, 8)
            }
            if let error = file.error { Text(error).foregroundStyle(.secondary) }
            if sidebar {
                ForEach(file.value.suffix(3)) { row($0) }
                if file.value.count > 3 {
                    Button("Show all \(file.value.count) Live Tabs") { model.openBoard(.liveTabs) }.buttonStyle(.plain)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 14)], spacing: 14) {
                        ForEach(file.value) { row($0) }
                    }.padding(4)
                }
                .overlay {
                    if file.value.isEmpty {
                        ContentUnavailableView("No Live Tabs yet", systemImage: "waveform",
                                               description: Text("Try a score, a delivery update or a price."))
                    }
                }
            }
        }
        .task(id: file.value.map { $0.paused ? nil : $0.id }) {
            while !Task.isCancelled, file.valid, file.value.contains(where: { !$0.paused }) {
                let visible = sidebar ? file.value.suffix(3) : file.value[...]
                for pin in visible {
                    guard !Task.isCancelled else { return }
                    await model.refreshLiveTab(pin, in: file)
                }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }

    private func row(_ pin: LiveTab) -> some View {
        let reading = pin.reading
        let allowed = model.boardAllows(reading.url)
        let stopped = pin.paused || !allowed
        return HStack(alignment: .top, spacing: 3) {
            Button {
                if let tab = model.store.tabs.first(where: { $0.url == reading.url }) { model.select(tab.id) }
                else { model.closeAppPage(); model.openNewTab(url: reading.url) }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Circle().fill(stopped ? Color.secondary : reading.failures > 0 ? .orange : .green)
                            .frame(width: 6, height: 6)
                        Text(reading.url.host() ?? reading.title).lineLimit(1)
                    }.font(.caption).foregroundStyle(.secondary)
                    Text(allowed ? reading.lastValue : "Site set to forget").font(.system(size: sidebar ? 13 : 17, weight: .medium))
                        .lineLimit(sidebar ? 2 : 6).multilineTextAlignment(.leading)
                    if stopped || reading.failures > 0 || !sidebar {
                        Text(stopped ? "Paused" : reading.failures > 0 ? "Couldn’t update · last value" :
                                "Checked \(reading.lastChecked.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!allowed).wispHelp(reading.title)
            Menu {
                Button("Refresh now") { Task { await model.refreshLiveTab(pin, in: file, force: true) } }
                    .disabled(stopped || file.checking != nil)
                Button(pin.paused ? "Resume" : "Pause") {
                    if let i = file.value.firstIndex(where: { $0.id == pin.id }) {
                        file.value[i].paused.toggle()
                        file.save()
                    }
                }
                Divider()
                Button("Unpin", role: .destructive) {
                    file.value.removeAll { $0.id == pin.id }
                    file.save()
                }
            } label: { Image(systemName: file.checking == pin.id ? "arrow.clockwise" : "ellipsis") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Live Tab options")
        }
        .padding(sidebar ? 9 : 16)
        .wispSurface(cornerRadius: 12)
        .environment(\.wispLightweight, true)
    }
}
