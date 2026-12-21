import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

struct BrowserView: View {
    @Bindable var model: StockWindow
    @FocusState private var focused: Bool
    @State private var query = ""
    @State private var search = ""
    @State private var history = [HistoryEntry]()
    @AppStorage(AppUpdates.preference) private var automaticUpdates = true
    @AppStorage("stock.engine") private var engine = SearchEngine.google
    @AppStorage("stock.motion") private var motion: MotionPreset = .standard
    @AppStorage("stock.lightweight") private var lightweight = true

    private var canCheck: Bool {
        automaticUpdates && model.keyWindow && model.app.usesGitHubUpdates && !model.profile.isPrivate
            && !model.hidden && model.section != .welcome && model.error == nil && model.updatePrompt == nil
    }

    var body: some View {
        HStack(spacing: 10) {
            if !model.hidden { sidebar.frame(width: 202) }
            VStack(spacing: 8) {
                if !model.hidden { toolbar }
                if model.finding {
                    TextField("Find on this page", text: $query)
                        .onSubmit { Task { _ = try? await model.current.webView?.find(query, configuration: WKFindConfiguration()) } }
                }
                HStack(spacing: 8) {
                    content.frame(maxWidth: .infinity, maxHeight: .infinity).clipShape(.rect(cornerRadius: 14))
                    if let (item, controller) = model.panel, model.section == nil {
                        VStack {
                            HStack {
                                Label(item.title, systemImage: item.symbol).font(.headline)
                                Spacer()
                                icon("Close", "xmark") { model.panel = nil }
                            }.padding()
                            HostedTool(controller: controller).id(ObjectIdentifier(controller))
                        }.frame(width: 310).wispSurface(cornerRadius: 14)
                    }
                }
            }
        }
        .padding(10).background(WindowBackdrop(theme: WispSage.theme)).tint(WispSage.accent)
        .environment(\.wispLightweight, lightweight)
        .environment(\.wispMotion, motion)
        .sheet(item: $model.updatePrompt) { prompt in
            if let updates = model.app.updates {
                UpdateSheet(prompt: prompt, updates: updates, window: model) { url in model.newTab(url) }
            }
        }
        .task(id: canCheck) {
            guard canCheck else { return }
            // Let the first window and restored tabs appear before checking.
            do {
                try await Task.sleep(for: .seconds(5))
                while canCheck, let updates = model.app.updates {
                    if let prompt = await updates.automatic(), !Task.isCancelled, canCheck {
                        model.updatePrompt = prompt
                        return
                    }
                    try await Task.sleep(for: .seconds(3600))
                }
            } catch { return }
        }
        .onChange(of: model.focusRequest) { focused = true }
        .onChange(of: model.section) { search = ""; focused = false }
        .alert(Brand.name, isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") { model.error = nil }
        } message: { Text(model.error ?? "") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
                Text(model.host.title).font(.title3.bold()).lineLimit(1)
                Spacer()
                icon("New tab", "plus") { model.newTab() }
            }.padding(.horizontal, 6)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(model.tabs, id: \.tab.id) { controller in
                        HStack {
                            Button { model.select(controller) } label: {
                                HStack {
                                    if let icon = controller.tab.favicon {
                                        Image(decorative: icon, scale: 2).resizable().frame(width: 16, height: 16)
                                    } else { Image(systemName: "globe") }
                                    Text(controller.tab.displayTitle).lineLimit(1)
                                    Spacer(minLength: 0)
                                }.contentShape(Rectangle())
                            }
                            icon("Close tab", "xmark") { model.close(controller) }
                        }.buttonStyle(.plain).padding(10)
                            .background(WispSage.accent.opacity(model.section == nil && controller === model.current ? 0.18 : 0), in: .rect(cornerRadius: 10))
                    }
                }
            }
            if !model.profile.isPrivate && !model.shelf.activeTools.isEmpty {
                Menu {
                    ForEach(model.shelf.activeTools) { item in
                        Button(item.title, systemImage: item.symbol) { Task { await model.shelf.open(item, in: model) } }
                    }
                } label: { Label("My tools", systemImage: "wrench.and.screwdriver") }
            }
            Divider()
            ForEach([StockWindow.Section.bookmarks,.history,.downloads,.mods,.settings]) { section in
                Button {
                    model.section = model.section == section ? nil : section
                } label: {
                    Label(section.rawValue, systemImage: symbol(section)).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8).padding(.vertical, 4).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(model.section == section ? WispSage.figureAccent : Color.primary)
            }
        }.padding(6)
    }

    private func symbol(_ section: StockWindow.Section) -> String {
        switch section {
        case .mods, .welcome: "square.grid.2x2"
        case .history: "clock"
        case .bookmarks: "bookmark"
        case .downloads: "arrow.down.circle"
        case .settings: "gearshape"
        }
    }

    private var toolbar: some View {
        let tab = model.current.tab
        return HStack(spacing: 12) {
            icon("Back", "chevron.left") { model.current.goBack() }.disabled(!tab.canGoBack)
            icon("Forward", "chevron.right") { model.current.goForward() }.disabled(!tab.canGoForward)
            icon(tab.isLoading ? "Stop" : "Reload", tab.isLoading ? "xmark" : "arrow.clockwise") {
                if tab.isLoading { model.current.stopLoading() } else { model.current.reload() }
            }
            HStack {
                if model.profile.isPrivate { Image(systemName: "theatermasks") }
                TextField("Search or enter address", text: $model.address).textFieldStyle(.plain).focused($focused)
                    .onSubmit { model.navigate(model.address); focused = false }
                icon("Bookmark page", model.bookmarks.contains { $0.url == tab.url } ? "bookmark.fill" : "bookmark") {
                    model.command("Bookmark page")
                }.disabled(tab.url == nil)
            }.padding(.horizontal, 12).padding(.vertical, 7).wispSurface(cornerRadius: 12)
            if !model.profile.isPrivate && model.app.extensions.hasEnabledExtensions {
                Menu("Extensions") {
                    ForEach(model.app.extensions.records.filter(\.isEnabled)) { record in
                        Button(record.name) {
                            model.app.extensions.contexts[record.id]?.performAction(for: model.adapters[tab.id])
                        }
                    }
                }.fixedSize()
            }
            if model.section != nil { icon("Return to tab", "xmark.circle") { model.section = nil } }
        }.padding(.horizontal, 5)
    }

    private func icon(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 18, height: 18) }
            .buttonStyle(.plain).accessibilityLabel(title).help(title)
    }

    @ViewBuilder private var content: some View {
        switch model.section {
        case .welcome, .mods: StoreView(model: model, welcome: model.section == .welcome).id(model.section)
        case .settings:
            Form {
                Picker("Search engine", selection: $engine) {
                    ForEach(SearchEngine.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Motion", selection: $motion) {
                    ForEach(MotionPreset.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Lightweight mode", isOn: $lightweight)
                Button("Choose optional tools") { model.section = .welcome }
                if model.app.usesGitHubUpdates, let updates = model.app.updates {
                    Section("Aeris " + updates.version.label) {
                        Toggle("Automatically check GitHub for updates", isOn: $automaticUpdates)
                        HStack {
                            Button("What’s New") { model.updatePrompt = .notes }
                            Spacer()
                            Button("Check for Updates…") { model.updatePrompt = .check }
                        }
                    }
                }
            }.formStyle(.grouped)
        case .history, .bookmarks, .downloads: list
        case nil:
            if model.current.tab.url != nil || model.current.webView != nil {
                WebPage(controller: model.current).id(model.current.tab.id)
            } else {
                VStack(spacing: 22) {
                    WispWordmark(size: 48).id(model.current.tab.id)
                    Button { focused = true } label: {
                        Label("Search or enter address", systemImage: "magnifyingglass")
                            .frame(width: 340, alignment: .leading).padding(15).wispSurface(cornerRadius: 20)
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                    if model.profile.isPrivate { Text("Private browsing").foregroundStyle(.secondary) }
                    else {
                        ForEach(model.bookmarks.prefix(5)) { bookmark in
                            Button(bookmark.displayTitle) { model.navigate(bookmark.url.absoluteString) }.buttonStyle(.plain).lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading) {
            Text(model.section?.rawValue ?? "").font(.largeTitle.bold())
            if model.section != .downloads { TextField("Search", text: $search).textFieldStyle(.roundedBorder) }
            List {
                if model.section == .downloads {
                    ForEach(DownloadManager.shared.items.filter { !$0.isPrivate || model.profile.isPrivate }) { item in
                        HStack {
                            Text(item.filename)
                            Spacer()
                            if item.isActive { Button("Cancel") { item.cancel() } }
                            else if item.canRetry { Button("Retry") { DownloadManager.shared.retry(item) } }
                            else { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.destination]) } }
                        }
                    }
                } else if model.section == .bookmarks {
                    ForEach(model.bookmarks.filter { search.isEmpty || ($0.displayTitle + $0.url.absoluteString).localizedCaseInsensitiveContains(search) }) { item in
                        row(item.displayTitle, item.url) {
                            try? await model.app.library?.deleteBookmark(id: item.id)
                            await model.app.refresh()
                        }
                    }
                } else {
                    ForEach(history) { item in
                        row(item.displayTitle, item.url) {
                            try? await model.app.library?.deleteHistory(ids: [item.id])
                            history.removeAll { $0.id == item.id }
                        }
                    }
                }
            }.scrollContentBackground(.hidden)
        }.padding(24).task(id: search + (model.section?.rawValue ?? "")) {
            guard model.section == .history else { return }
            let results = search.isEmpty ? try? await model.app.library?.recentHistory(limit: 500)
                : try? await model.app.library?.searchHistory(search, limit: 500)
            if !Task.isCancelled { history = results ?? [] }
        }
    }

    private func row(_ title: String, _ url: URL, remove: @escaping @MainActor () async -> Void) -> some View {
        HStack {
            Button { model.navigate(url.absoluteString) } label: {
                VStack(alignment: .leading) { Text(title); Text(url.absoluteString).foregroundStyle(.secondary) }.lineLimit(1)
            }.buttonStyle(.plain)
            Spacer()
            Button("Remove") { Task { await remove() } }
        }
    }
}

private struct WebPage: NSViewRepresentable {
    let controller: TabWebController
    func makeNSView(context: Context) -> WKWebView { controller.ensureWebView() }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

private struct HostedTool: NSViewControllerRepresentable {
    let controller: NSViewController
    func makeNSViewController(context: Context) -> NSViewController { controller }
    func updateNSViewController(_ controller: NSViewController, context: Context) {}
}
