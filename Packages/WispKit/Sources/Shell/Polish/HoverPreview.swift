import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// The tab and its floating preview share a short grace period while the pointer crosses the gap.
struct HoverPreview: ViewModifier {
    let model: BrowserWindowModel
    let tab: BrowserTab
    @State private var hovered = false
    @State private var reading = false
    @State private var shown = false

    private var eligible: Bool {
        model.settings.settings.polish.previews && !model.isLockedOut && model.panicCover == nil
            && model.draggingTabID == nil && model.draggingFolderID == nil && !model.commandBar.isPresented
            && model.store.selectedID != tab.id && model.store.selectedSplit?.contains(tab.id) != true
            && !model.isProtected(tab.url) && !model.isProtected(model.liveWebView(for: tab.id)?.url)
            && tab.url != nil && model.videoWindowTabID != tab.id
    }

    private var placement: WispPopoverPlacement {
        switch model.settings.settings.layout {
        case .sidebarLeft: .at(CGPoint(x: model.shownSidebarWidth - 8, y: -24))
        case .sidebarRight: .at(CGPoint(x: -350, y: -24))
        case .compactTop: .below
        case .compactBottom: .above
        }
    }

    func body(content: Content) -> some View {
        content.onHover { hovered = $0 }
            .task(id: hovered && tab.isSleeping ? tab.id : nil) {
                if hovered && tab.isSleeping { await model.prepareSleepingTab(tab) }
            }
            .onChange(of: hovered) { _, inside in
                if !inside { clearPreparedSnapshot() }
            }
            .task(id: (hovered || reading) && eligible) {
                if (hovered || reading) && eligible {
                    guard !shown else { return }
                    do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
                    if !WispPopoverState.isOpen && eligible { shown = true }
                } else if shown {
                    if eligible {
                        do { try await Task.sleep(for: .milliseconds(270)) } catch { return }
                    }
                    shown = false
                }
            }
            .wispPopover(isPresented: $shown, placement: placement) {
                if eligible {
                    HoverCard(model: model, tab: tab) { shown = false }
                        .onHover { reading = $0 }
                }
            }
            .onChange(of: shown) { if !shown { reading = false } }
            .onDisappear { shown = false; hovered = false; reading = false; clearPreparedSnapshot() }
    }

    private func clearPreparedSnapshot() {
        if tab.isSleeping, tab.sleepSnapshotIsStored, !model.isVisible(tab.id) { tab.sleepSnapshot = nil }
    }
}

private struct HoverCard: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    let dismiss: () -> Void
    @State private var image: NSImage?
    @State private var pending: CGFloat = 0
    @State private var status: String?

    var body: some View {
        let live = !tab.isSleeping && model.liveWebView(for: tab.id) != nil
        VStack(alignment: .leading, spacing: 9) {
            Text(tab.displayTitle).font(.headline).lineLimit(2)
            ZStack {
                Color.primary.opacity(0.04)
                if let image { Image(nsImage: image).resizable().scaledToFit() }
                else { Image(systemName: tab.isSleeping ? "moon" : "globe").font(.largeTitle) }
                if live {
                    PreviewScroll { delta in pending += delta }
                }
            }
            .frame(width: 320, height: 184).clipShape(RoundedRectangle(cornerRadius: 8))
            HStack {
                Text(status ?? (live ? "Scroll to move the page" : tab.isSleeping ? "Sleeping" : "Open to load this page")).font(.caption)
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                if live, model.isEnabled(.media) {
                    Button {
                        guard let web = model.liveWebView(for: tab.id) else { return }
                        Task { status = await TabGlance.togglePlayback(web) ? nil : "No playable media" }
                    } label: { Image(systemName: "playpause.fill") }.wispHelp("Play or pause")
                    TabAudioButton(model: model, tab: tab)
                }
                Button("Open") { dismiss(); model.select(tab.id) }
            }
        }
        .padding(12).frame(width: 344)
        .task(id: tab.url) {
            if live, let web = model.liveWebView(for: tab.id) {
                repeat {
                    let distance = pending
                    pending = 0
                    if let next = await TabGlance.image(web, scrollingBy: distance) { image = next }
                    for _ in 0..<12 where pending == 0 {
                        do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                    }
                } while !Task.isCancelled && !tab.isSleeping && model.liveWebView(for: tab.id) === web
            } else if let data = tab.loadSleepSnapshot() { image = NSImage(data: data) }
        }
    }
}

private struct PreviewScroll: NSViewRepresentable {
    let scroll: (CGFloat) -> Void
    func makeNSView(context: Context) -> Wheel { Wheel() }
    func updateNSView(_ view: Wheel, context: Context) { view.scroll = scroll }
    final class Wheel: NSView {
        var scroll: (CGFloat) -> Void = { _ in }
        override func scrollWheel(with event: NSEvent) {
            scroll(-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 2 : 36))
        }
    }
}
