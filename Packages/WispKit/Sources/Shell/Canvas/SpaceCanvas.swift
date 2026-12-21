import AppKit
import BrowserCore
import DesignSystem
import Screenshots
import SwiftUI
import UniformTypeIdentifiers

extension CanvasDocument {
    /// Stagger additions at the same spot so the previous card's handle stays reachable.
    mutating func add(_ content: CanvasCard.Content, title: String, at point: CGPoint, id: UUID = UUID()) {
        var card = CanvasCard(content: content, title: title, center: viewport.world(point), id: id)
        // Keep a repeated add near the visible center even on a crowded board.
        let origin = card.frame.origin
        for step in [0, 1, -1, 2, -2] {
            card.frame.origin = CGPoint(x: origin.x + CGFloat(step * 28), y: origin.y + CGFloat(step * 36))
            if !cards.contains(where: { abs($0.frame.minX - card.frame.minX) < 24 && abs($0.frame.minY - card.frame.minY) < 24 }) {
                break
            }
        }
        cards.append(card)
    }
}

/// One unbounded board per Space. Keep running cards mounted across pans, even outside the viewport.
struct SpaceCanvas: View {
    let model: BrowserWindowModel
    let file: SpaceFile<CanvasDocument>
    @State private var readers = CanvasReaders()
    @State private var active = CanvasPreviews()
    @State private var message: String?
    @State private var address = ""
    @State private var enteringURL = false
    @GestureState private var translation = CGSize.zero
    @GestureState private var scale: CGFloat = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: proxy.size.width, height: max(1, proxy.size.height - 59))
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            VStack(spacing: 0) {
                toolbar(center)
                    .frame(height: 58)
                    .padding(.leading, 18).padding(.trailing, 48)
                Divider()
                plane(size, center: center)
                    .overlay(alignment: .bottom) { controls(size, center: center).padding(14) }
            }
            .disabled(!file.valid)
            .overlay(alignment: .top) {
                if let error = file.error ?? message {
                    Button(error) { message = nil }.padding(12).wispSurface().padding(.top, 64)
                }
            }
            .alert("Add a website", isPresented: $enteringURL) {
                TextField("https://example.com", text: $address)
                Button("Cancel", role: .cancel) {}
                Button("Add") {
                    let input = address.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !input.isEmpty, let url = URL(string: input.contains("://") ? input : "https://" + input),
                          model.boardAllows(url) else {
                        message = "Choose a web address that isn’t set to forget."
                        return
                    }
                    add(.website(url), title: url.host() ?? input, at: center)
                }
            }
        }
        .onDisappear { if file.valid { file.save() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in file.save() }
    }

    private func toolbar(_ center: CGPoint) -> some View {
        HStack(spacing: 16) {
            WispPageTitle("Canvas").fixedSize()
            if active.count > 1 {
                Button { active = CanvasPreviews() } label: {
                    Image(systemName: "stop.circle")
                }
                .accessibilityLabel("Stop all previews")
                .wispHelp("Stop all previews (\(active.count))")
            }
            Spacer(minLength: 0)
            ViewThatFits(in: .horizontal) {
                actions(center).fixedSize()
                actions(center).labelStyle(.iconOnly).fixedSize()
                Menu("Add") { actions(center) }.fixedSize()
            }
        }
    }

    private func actions(_ center: CGPoint) -> some View {
        HStack(spacing: 8) {
            if model.assistantMode(.compareTabs) != .off {
                Button {
                    let cards = file.value.cards.filter { card in
                        if case .website = card.content { return active.contains(card.id) }
                        return true
                    }
                    let sources = readers.sources(cards, model: model)
                    let owner = model
                    let board = file
                    model.research = ResearchRequest(space: model.spaceID, title: "Ask Canvas", sources: sources,
                                                     picked: [], saveToCanvas: { [weak owner, weak board] text in
                        guard let model = owner, let file = board, file.valid, model.canUseBoards,
                              file === SpaceBoards.canvas(model.spaceID) else { return }
                        file.value.add(.note(text), title: "Research brief", at: center)
                        file.save()
                    })
                } label: { Label("Ask", systemImage: "sparkles") }
                .wispHelp("Ask about notes and open previews")
            }
            Button { add(.note(""), title: "Note", at: center) } label: { Label("Note", systemImage: "note.text") }
                .wispHelp("Add a note")
            Menu {
                Button("Enter address…") { address = ""; enteringURL = true }
                Divider()
                ForEach(model.store.tabs) { tab in
                    if let url = tab.url, model.boardAllows(url) {
                        Button(String(tab.displayTitle.prefix(64))) { add(.website(url), title: tab.displayTitle, at: center) }
                    }
                }
            } label: { Label("Website", systemImage: "globe") }
            .fixedSize().accessibilityLabel("Add a website or open tab").wispHelp("Add a website or open tab")
            Button { capture(center) } label: { Label("Screenshot", systemImage: "camera") }
                .disabled(model.selectedTab?.url.map(model.boardAllows) != true)
                .wispHelp("Capture the selected tab")
            Button { chooseMedia(center) } label: { Label("Media", systemImage: "photo.on.rectangle") }
                .wispHelp("Add an image or video")
        }
    }

    private func controls(_ size: CGSize, center: CGPoint) -> some View {
        HStack(spacing: 12) {
            Button { zoom(file.value.viewport.zoom / 1.25, center) } label: { Image(systemName: "minus") }
                .accessibilityLabel("Zoom out").wispHelp("Zoom out")
            Button(Double(file.value.viewport.zoom).formatted(.percent.precision(.fractionLength(0)))) { zoom(1, center) }
                .monospacedDigit().wispHelp("Actual size")
            Button { zoom(file.value.viewport.zoom * 1.25, center) } label: { Image(systemName: "plus") }
                .accessibilityLabel("Zoom in").wispHelp("Zoom in")
            Divider().frame(height: 16)
            Button {
                withMotion(model.motion) { file.value.viewport.fit(file.value.cards, in: size) }
                file.save()
            } label: { Label("Fit", systemImage: "arrow.up.left.and.arrow.down.right") }
        }
        .font(.system(size: 12, weight: .medium)).buttonStyle(.plain)
        .fixedSize()
        .padding(.horizontal, 16).padding(.vertical, 10).wispSurface(cornerRadius: 20)
        .environment(\.wispLightweight, true)
        .wispShadow(radius: 6, y: 2, opacity: 0.08)
    }

    private func plane(_ size: CGSize, center: CGPoint) -> some View {
        let viewport = viewport(center)
        let visible = CGRect(origin: .zero, size: size)
        return ZStack(alignment: .topLeading) {
            Canvas { context, bounds in
                let spacing = max(14, viewport.zoom * 24)
                var dots = Path()
                for x in stride(from: viewport.offset.width.truncatingRemainder(dividingBy: spacing), to: bounds.width, by: spacing) {
                    for y in stride(from: viewport.offset.height.truncatingRemainder(dividingBy: spacing), to: bounds.height, by: spacing) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.7, height: 1.7))
                    }
                }
                context.fill(dots, with: .color(.primary.opacity(0.16)))
            }
            .background(Color.primary.opacity(scheme == .dark ? 0.025 : 0.018))
            .contentShape(Rectangle())
            .gesture(DragGesture(coordinateSpace: .global)
                .updating($translation) { value, state, _ in state = value.translation }
                .onEnded { value in
                    file.value.viewport.offset.width += value.translation.width
                    file.value.viewport.offset.height += value.translation.height
                    file.save()
                })
            .overlay {
                if file.value.cards.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "square.on.square").font(.system(size: 34))
                        Text("A canvas for this Space").wispTitleFont(21)
                        Text("Add a note, website or media above.\nDrag the background to move around.")
                            .multilineTextAlignment(.center).foregroundStyle(.secondary)
                    }.allowsHitTesting(false)
                }
            }
            ForEach(file.value.cards) { card in
                let origin = viewport.screen(card.frame.origin)
                let frame = CGRect(origin: origin, size: CGSize(width: card.frame.width * viewport.zoom,
                                                                height: card.frame.height * viewport.zoom))
                if visible.intersects(frame) || active.contains(card.id) {
                    CanvasTile(model: model, file: file, card: card, zoom: viewport.zoom, active: $active, readers: readers)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .simultaneousGesture(MagnifyGesture()
            .updating($scale) { value, state, _ in state = value.magnification }
            .onEnded { zoom(file.value.viewport.zoom * $0.magnification, center) })
    }

    private func viewport(_ center: CGPoint) -> CanvasViewport {
        var view = file.value.viewport
        if scale != 1 { view.setZoom(view.zoom * scale, at: center) }
        view.offset.width += translation.width
        view.offset.height += translation.height
        return view
    }

    private func zoom(_ scale: CGFloat, _ center: CGPoint) {
        file.value.viewport.setZoom(scale, at: center)
        file.save()
    }

    private func add(_ content: CanvasCard.Content, title: String, at point: CGPoint, id: UUID = UUID()) {
        guard file.valid, model.canUseBoards, file === SpaceBoards.canvas(model.spaceID) else { return }
        message = nil
        file.value.add(content, title: title, at: point, id: id)
        file.save()
    }

    private func capture(_ point: CGPoint) {
        guard let tab = model.selectedTab, let web = model.liveWebView(for: tab.id), let url = tab.url,
              model.boardAllows(url) else { return }
        guard !model.isProtected(url), !model.isProtected(web.url) else {
            message = "Screenshots are off for protected sites."
            return
        }
        Task {
            guard !model.isProtected(web.url), let picture = try? await PageCapture.visibleArea(of: web), tab.url == url,
                  !model.isProtected(url), !model.isProtected(web.url) else {
                message = "Couldn’t capture this tab."
                return
            }
            image(NSBitmapImageRep(cgImage: picture), title: tab.displayTitle, at: point)
        }
    }

    private func chooseMedia(_ point: CGPoint) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .movie]
        panel.message = "Images are copied. Videos play from their original file."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) == true {
            add(.movie(url), title: url.lastPathComponent, at: point)
        } else if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 2400,
                    kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary) {
            image(NSBitmapImageRep(cgImage: cg), title: url.lastPathComponent, at: point)
        } else { message = "Couldn’t open that file." }
    }

    private func image(_ bitmap: NSBitmapImageRep, title: String, at point: CGPoint) {
        guard file.valid, model.canUseBoards, file === SpaceBoards.canvas(model.spaceID),
              let data = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { return }
        let id = UUID()
        do {
            try file.makeDirectory()
            try data.write(to: file.imageURL(id), options: .atomic)
            add(.image, title: title, at: point, id: id)
        } catch { message = "Couldn’t save the image." }
    }
}
