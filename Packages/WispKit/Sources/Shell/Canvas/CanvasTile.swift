import AVKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

/// The title strip moves a card even when its contents are accepting clicks, scrolling or typing.
struct CanvasTile: View {
    let model: BrowserWindowModel
    let file: SpaceFile<CanvasDocument>
    let card: CanvasCard
    let zoom: CGFloat
    @Binding var active: CanvasPreviews
    var readers: CanvasReaders? = nil
    @GestureState private var movement = CGSize.zero
    @GestureState private var resize = CGSize.zero
    @FocusState private var titleFocused: Bool
    @State private var confirming = false

    private var playing: Bool { active.contains(card.id) }

    var body: some View {
        let frame = card.adjusting(by: resize, resizing: true)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "circle.grid.2x3.fill").foregroundStyle(.tertiary)
                    Text(card.title).lineLimit(1).font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle()).gesture(drag(resizing: false))
                .onTapGesture { front(); file.save() }
                .focusable()
                .focused($titleFocused)
                .overlay { if titleFocused { RoundedRectangle(cornerRadius: 4).stroke(Color.accentColor, lineWidth: 2) } }
                .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow]) { key in
                    let dx = key.key == .leftArrow ? -16 : key.key == .rightArrow ? 16 : 0
                    let dy = key.key == .upArrow ? -16 : key.key == .downArrow ? 16 : 0
                    adjust(CGSize(width: dx, height: dy), resizing: key.modifiers.contains(.shift))
                    return .handled
                }
                .onKeyPress(.return) { front(); file.save(); return .handled }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(card.title)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { front(); file.save() }
                .accessibilityAction(named: "Move left") { adjust(CGSize(width: -16, height: 0)) }
                .accessibilityAction(named: "Move right") { adjust(CGSize(width: 16, height: 0)) }
                .accessibilityAction(named: "Move up") { adjust(CGSize(width: 0, height: -16)) }
                .accessibilityAction(named: "Move down") { adjust(CGSize(width: 0, height: 16)) }
                .accessibilityAction(named: "Enlarge") { adjust(CGSize(width: 16, height: 16), resizing: true) }
                .accessibilityAction(named: "Shrink") { adjust(CGSize(width: -16, height: -16), resizing: true) }
                .wispHelp("Arrows move · Shift and arrows resize · Return brings forward")
                if playing {
                    Button { active.stop(card.id) } label: { Image(systemName: "stop.fill") }.accessibilityLabel("Stop preview · \(card.title)").wispHelp("Stop preview")
                }
                if case .website(let url) = card.content, model.boardAllows(url) {
                    Button { model.closeAppPage(); model.openNewTab(url: url) } label: {
                        Image(systemName: "arrow.up.right.square")
                    }.accessibilityLabel("Open in a tab · \(card.title)").wispHelp("Open in a tab")
                }
                Button { confirming = true } label: { Image(systemName: "xmark") }.accessibilityLabel("Remove from Canvas · \(card.title)").wispHelp("Remove from Canvas")
            }
            .buttonStyle(.plain).padding(.horizontal, 12).frame(height: 36)
            Divider()
            contents.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        }
        .frame(width: frame.width, height: frame.height)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .wispSurface(cornerRadius: 14)
        // Stacked cards need opaque backs so text on the next card never shows through.
        .environment(\.wispLightweight, true)
        .wispShadow(radius: 7, y: 3, opacity: 0.08)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.down.right").font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 22).background(.background, in: Circle()).padding(3)
                .contentShape(Rectangle()).gesture(drag(resizing: true)).wispHelp("Drag to resize")
        }
        .scaleEffect(zoom)
        .offset(movement)
        .alert("Remove this card?", isPresented: $confirming) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                active.stop(card.id)
                file.value.cards.removeAll { $0.id == card.id }
                if file.save() { try? FileManager.default.removeItem(at: file.imageURL(card.id)) }
            }
        }
    }

    @ViewBuilder private var contents: some View {
        switch card.content {
        case .note(let text):
            TextEditor(text: Binding(get: {
                if let current = file.value.cards.first(where: { $0.id == card.id }), case .note(let value) = current.content {
                    return value
                }
                return text
            }, set: { value in
                guard let index = file.value.cards.firstIndex(where: { $0.id == card.id }) else { return }
                file.value.cards[index].content = .note(value)
                file.saveSoon()
            }))
            .accessibilityLabel("Canvas note")
            .font(.system(size: 15)).scrollContentBackground(.hidden).padding(10)
            .background(Color.yellow.opacity(0.12))
            .overlay(alignment: .topLeading) {
                if text.isEmpty { Text("Write a note…").foregroundStyle(.secondary).padding(14).allowsHitTesting(false) }
            }
        case .website(let url):
            if !model.boardAllows(url) { Text("Preview unavailable") }
            else if playing { CanvasWebPreview(url: url, profile: model.profile, id: card.id, readers: readers) }
            else { activate("Open preview", subtitle: url.host() ?? url.absoluteString, icon: "globe") }
        case .movie(let url):
            if !url.isFileURL || !FileManager.default.fileExists(atPath: url.path) { Text("Video file unavailable") }
            else if playing { CanvasMovie(url: url) }
            else { activate("Play video", subtitle: url.lastPathComponent, icon: "play.circle") }
        case .image:
            CanvasImage(url: file.imageURL(card.id))
        }
    }

    private func activate(_ label: String, subtitle: String, icon: String) -> some View {
        VStack(spacing: 11) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(.secondary)
            Text(subtitle).lineLimit(1)
            Button(label) { front(); active.start(card); file.save() }.fixedSize()
        }.padding(.horizontal)
    }

    private func front() {
        guard file.value.cards.last?.id != card.id,
              let index = file.value.cards.firstIndex(where: { $0.id == card.id }) else { return }
        let current = file.value.cards.remove(at: index)
        file.value.cards.append(current)
    }

    private func delta(_ translation: CGSize) -> CGSize {
        CGSize(width: translation.width / zoom, height: translation.height / zoom)
    }

    private func adjust(_ delta: CGSize, resizing: Bool = false) {
        guard let index = file.value.cards.firstIndex(where: { $0.id == card.id }) else { return }
        file.value.cards[index].frame = file.value.cards[index].adjusting(by: delta, resizing: resizing)
        front()
        file.save()
    }

    private func drag(resizing: Bool) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .updating(resizing ? $resize : $movement) { value, state, _ in
                state = resizing ? delta(value.translation) : value.translation
            }
            .onEnded { value in
                adjust(delta(value.translation), resizing: resizing)
            }
    }
}

private struct CanvasImage: View {
    let url: URL
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().scaledToFit() }
            else { Text("Image unavailable") }
        }.task(id: url) { image = NSImage(contentsOf: url) }
    }
}

private struct CanvasMovie: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {}
    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}

/// Use the normal tab navigation policies, Shields and Space cookies. Release the process on stop.
private struct CanvasWebPreview: NSViewRepresentable {
    let url: URL
    let profile: WebProfile
    let id: UUID
    let readers: CanvasReaders?

    func makeCoordinator() -> TabWebController { TabWebController(tab: BrowserTab(url: url), profile: profile) }
    func makeNSView(context: Context) -> WKWebView {
        let view = context.coordinator.ensureWebView()
        readers?.views.setObject(view, forKey: id as NSUUID)
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
    static func dismantleNSView(_ view: WKWebView, coordinator: TabWebController) { coordinator.tearDown() }
}
