import BrowserCore
import DesignSystem
import SwiftUI

struct StoreView: View {
    let model: StockWindow
    let welcome: Bool
    @State private var search = ""
    @State private var category = "All"
    @State private var removing: StoreListing?
    private var shelf: ModShelf { model.shelf }
    private var categories: [String] { ["All","Installed","Extensions"] + Set(shelf.items.map(\.category)).sorted() }
    private var matching: [StoreListing] {
        shelf.items.filter { item in
            if welcome { return item.category == "Essentials" }
            if category == "Installed" {
                guard shelf.installed.contains(item.id) || shelf.outdated.contains(item.id) else { return false }
            } else if category != "All" && category != item.category { return false }
            return search.isEmpty || [item.title, item.summary, item.category].joined(separator: " ").localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                WispMark(size: welcome ? 84 : 36, drawsIn: welcome)
                Text(welcome ? "Make \(Brand.name) yours" : "Mods").font(.largeTitle.bold())
                Spacer()
                if !welcome {
                    TextField("Search mods", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                    Picker("Show", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(width: 155)
                }
            }.padding(.bottom, 18)
            if let problem = shelf.problem { Text(problem).foregroundStyle(.red).padding(.bottom, 12) }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if welcome {
                        Text("Start with just the browser, or download the extras you want. You can add or remove them later in Mods.")
                            .font(.body).foregroundStyle(.secondary)
                        ForEach(matching) { card($0) }
                    } else if category != "Extensions" {
                        if category == "All" && search.isEmpty && !shelf.suggestions.isEmpty {
                            Text("Recommended for you").font(.title2.bold())
                            Text("Based on the mods installed on this Mac.").foregroundStyle(.secondary)
                            grid(shelf.suggestions)
                        }
                        Text(category == "All" ? "All mods" : category).font(.title2.bold())
                        if matching.isEmpty { Text(category == "Installed" ? "No mods installed." : "No matching mods.") }
                        grid(matching)
                    }
                    if welcome || category == "Extensions" {
                        Divider()
                        StockExtensions(service: model.app.extensions)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(4)
            }
            if welcome {
                HStack {
                    Text("All downloads are optional.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Start browsing") {
                        UserDefaults.standard.set(true, forKey: "wisp.stock.intro")
                        model.section = nil
                        model.focusRequest += 1
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }.padding(.top, 16)
            }
        }.padding(28).frame(maxWidth: welcome ? 750 : 1160)
        .confirmationDialog("Remove this mod?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            presenting: removing) { item in
            Button("Uninstall " + item.title, role: .destructive) { change(item, .remove) }
        } message: { item in
            Text(item.kind == .rules ? "\(Brand.name) will delete the mod and its downloaded filter lists." : "\(Brand.name) will delete the mod file. Your saved work stays on this Mac.")
        }
    }

    private func grid(_ items: [StoreListing]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 335), spacing: 14)], spacing: 14) {
            ForEach(items) { card($0) }
        }
    }

    private func card(_ item: StoreListing) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.symbol).font(.title2).foregroundStyle(WispSage.figureAccent)
                .frame(width: 40, height: 40).background(WispSage.accent.opacity(0.13), in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.headline)
                Text(item.summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(item.category + "  ·  " + ByteCountFormatter.string(fromByteCount: Int64(item.bytes), countStyle: .file)).font(.caption).foregroundStyle(.secondary)
                if item.kind == .rules && !shelf.blocking.status.isEmpty { Text(shelf.blocking.status).font(.caption) }
                if shelf.outdated.contains(item.id) { Text("Needs an update").font(.caption) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing) {
                if shelf.busy.contains(item.id) { ProgressView().controlSize(.small) }
                else {
                    if shelf.installed.contains(item.id) {
                        Toggle("Enabled", isOn: Binding(get: { shelf.active(item) }, set: { change(item, $0 ? .enable : .pause) }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        if !welcome && !model.profile.isPrivate && shelf.activeTools.contains(item) {
                            Button("Open") { Task { await shelf.open(item, in: model) } }
                        }
                    } else {
                        Button(shelf.outdated.contains(item.id) ? "Update" : "Get") { change(item, .install) }
                            .buttonStyle(.borderedProminent)
                    }
                    if shelf.installed.contains(item.id) || shelf.outdated.contains(item.id) {
                        Button("Uninstall") { removing = item }.font(.caption).buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
            }
        }.padding(14).frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading).wispSurface(cornerRadius: 16)
            .environment(\.wispLightweight, true)
    }
    private func change(_ item: StoreListing, _ action: ModShelf.Change) {
        Task { await shelf.change(item, action) }
    }
}
