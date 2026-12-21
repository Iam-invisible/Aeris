import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// Keeps layout editing out of the tab list so arranging controls never competes with a tab drag.
struct PolishSettings: View {
    let settings: SettingsStore
    @State private var editing = false

    var body: some View {
        Section("Tabs and window") {
            Toggle("Group adjacent tabs from the same site", isOn: settings.binding(\.polish.islands))
            Toggle("Interactive tab previews on hover", isOn: settings.binding(\.polish.previews))
            Toggle("Slide pages when switching tabs", isOn: settings.binding(\.polish.transitions))
            Toggle("Tint the window to match the page", isOn: settings.binding(\.polish.adaptiveTint))
            if settings.settings.layout.isSidebar && !settings.settings.compactSidebar {
                Toggle("Widen the sidebar on hover", isOn: settings.binding(\.polish.expandsSidebar))
            }
            Button(editing ? "Done arranging sidebar" : "Arrange full sidebar…") { editing.toggle() }
            if editing {
                LayoutEditor(order: settings.binding(\.polish.sections), hidden: settings.binding(\.polish.hiddenSections),
                             required: [.tabs])
                Text("Controls row").font(.headline)
                LayoutEditor(order: settings.binding(\.polish.controls), hidden: settings.binding(\.polish.hiddenControls),
                             required: [])
                Button("Restore sidebar order and visibility") {
                    settings.update {
                        $0.polish.sections = WindowPolish.Section.allCases
                        $0.polish.controls = WindowPolish.Control.allCases
                        $0.polish.hiddenControls = []
                        $0.polish.hiddenSections = []
                    }
                }
            }
        }
        Section {
            Toggle("Show start page for new tabs", isOn: settings.binding(\.polish.startOnNewTab))
            StartOptions(settings: settings)
        } header: { Text("Start page") } footer: {
            Text("Drag widgets by their titles to arrange them. Open the page anytime from View › Start Page.")
        }
    }
}

private struct LayoutEditor<Item: RawRepresentable & Hashable>: View where Item.RawValue == String {
    @Binding var order: [Item]
    @Binding var hidden: Set<Item>
    let required: Set<Item>
    var body: some View {
        ForEach(order, id: \.self) { item in
            HStack {
                Toggle(item.rawValue, isOn: Binding(get: { !hidden.contains(item) }, set: { show in
                    if show { hidden.remove(item) } else { hidden.insert(item) }
                })).disabled(required.contains(item))
                Spacer()
                Button { move(item, -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(order.first == item).accessibilityLabel("Move \(item.rawValue) up")
                Button { move(item, 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(order.last == item).accessibilityLabel("Move \(item.rawValue) down")
            }
        }
    }
    private func move(_ item: Item, _ delta: Int) {
        guard let index = order.firstIndex(of: item), order.indices.contains(index + delta) else { return }
        var next = order
        next.swapAt(index, index + delta)
        order = next
    }
}

struct StartOptions: View {
    let settings: SettingsStore
    @State private var city = ""
    @State private var failed = false

    var body: some View {
        ForEach(WindowPolish.Widget.allCases, id: \.self) { widget in
            Toggle(widget.rawValue, isOn: Binding(get: { settings.settings.polish.widgets.contains(widget) }, set: { on in
                settings.update {
                    $0.polish.widgets.removeAll { $0 == widget }
                    if on { $0.polish.widgets.append(widget) }
                }
            }))
        }
        if settings.settings.polish.widgets.contains(.weather) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Weather sends your chosen city and its coordinates to Open-Meteo.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    TextField("City", text: $city)
                    Button("Apply") { settings.update { $0.polish.city = city.trimmingCharacters(in: .whitespacesAndNewlines) } }
                }
            }.onAppear { city = settings.settings.polish.city }
        }
        HStack {
            Button("Choose wallpaper…") { choose() }
            if settings.settings.polish.wallpaper != nil {
                Button("Remove wallpaper") { replace(with: nil) }
            }
        }
        if failed { Text("Couldn’t read that image. Try a different file.") }
    }

    private func replace(with id: UUID?) {
        let previous = settings.settings.polish.wallpaper
        settings.update { $0.polish.wallpaper = id }
        if let previous { try? FileManager.default.removeItem(at: StartWallpaper.file(previous)) }
        failed = false
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let id = UUID()
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2880,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary),
              let data = NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.88]),
              (try? data.write(to: StartWallpaper.file(id), options: .atomic)) != nil else { failed = true; return }
        replace(with: id)
    }
}

struct StartWallpaper: View {
    let id: UUID
    @State private var image: NSImage?
    static func file(_ id: UUID) -> URL { Brand.applicationSupportURL.appendingPathComponent("wallpaper-\(id).jpg") }

    var body: some View {
        GeometryReader { proxy in
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height).clipped().opacity(0.4)
            }
        }.task(id: id) { image = NSImage(contentsOf: Self.file(id)) }.allowsHitTesting(false)
    }
}
