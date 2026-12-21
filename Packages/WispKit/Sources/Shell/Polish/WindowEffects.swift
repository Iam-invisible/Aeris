import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine
import WebKit

extension BrowserWindowController {
    @objc func toggleZenMode(_ sender: Any?) { model.toggleZen() }
    @objc func showStartPage(_ sender: Any?) {
        model.closeAppPage()
        if model.commandBar.isPresented { model.dismissCommandBar() }
        if !model.showsStartPage { model.openNewTab(url: nil) }
    }
}

extension BrowserWindowModel {
    func showsControl(_ control: WindowPolish.Control) -> Bool {
        guard isSidebarVisible, !isZen, !isFocusing else { return false }
        let layout = settings.settings
        return !layout.layout.isSidebar || isSidebarCompact ||
            (!layout.polish.hiddenSections.contains(.controls) && !layout.polish.hiddenControls.contains(control))
    }

    func toggleZen() {
        guard !isFocusing || isZen else { return }
        if !isZen {
            closeAppPage()
            closePeek()
            closeOverview()
            if commandBar.isPresented { dismissCommandBar() }
        }
        withMotion(motion) { isZen.toggle() }
    }
}

/// Temporarily widen the full sidebar without committing that width to the resize preference.
struct ReadingWidth: ViewModifier {
    let model: BrowserWindowModel
    @State private var hovering = false

    func body(content: Content) -> some View {
        let settings = model.settings.settings
        let allowed = settings.polish.expandsSidebar && model.sidebarLiveWidth == nil
        let grow = allowed && (hovering || (model.sidebarReadingWidth != nil && WispPopoverState.isOpen))
        content.frame(width: model.sidebarWidth)
            .onHover { hovering = $0 }
            .onChange(of: model.sidebarLiveWidth != nil) {
                if model.sidebarLiveWidth != nil {
                    hovering = false
                    model.sidebarReadingWidth = nil
                }
            }
            .task(id: grow) {
                guard grow != (model.sidebarReadingWidth != nil) else { return }
                do { try await Task.sleep(for: .milliseconds(grow ? 340 : 180)) } catch { return }
                guard model.draggingTabID == nil || !grow else { return }
                let wide = WindowPolish.expandedWidth(saved: settings.sidebarWidth,
                                                     window: Double(model.hostWindow?.frame.width ?? 0))
                withMotion(model.motion) { model.sidebarReadingWidth = grow ? wide : nil }
            }
            .onDisappear { model.sidebarReadingWidth = nil }
    }
}

/// Give the incoming page a small directional cue without remounting or snapshotting the web view.
struct TabArrival: ViewModifier {
    let model: BrowserWindowModel
    @State private var offset: CGFloat = 0
    func body(content: Content) -> some View {
        content.offset(x: offset).clipped()
            .onChange(of: model.store.selectedID) { old, new in
                guard model.settings.settings.polish.transitions, model.motion.allowsAmbientMotion,
                      !model.lightweight, model.store.selectedSplit == nil,
                      let old, let new else { return }
                let order = model.store.orderedTabs
                guard let from = order.firstIndex(where: { $0.id == old }),
                      let to = order.firstIndex(where: { $0.id == new }) else { return }
                withTransaction(Transaction(animation: nil)) { offset = from < to ? 12 : -12 }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(16))
                    withMotion(model.motion) { offset = 0 }
                }
            }
    }
}

/// Only the surrounding chrome is tinted. WebKit supplies the site's preferred theme color or page background.
struct PageChromeTint: View {
    let model: BrowserWindowModel
    @State private var color = Color.clear
    var body: some View {
        if model.settings.settings.polish.adaptiveTint, !model.isPrivate, !model.isLockedOut, model.panicCover == nil,
           model.appPage == nil, let tab = model.selectedTab, tab.url != nil {
            color.opacity(0.22).allowsHitTesting(false)
                .task(id: TintKey(id: tab.id, url: tab.url, loading: tab.isLoading)) {
                    let web = model.liveWebView(for: tab.id)
                    let next = web?.themeColor ?? web?.underPageBackgroundColor ?? .clear
                    withMotion(model.motion) { color = Color(nsColor: next) }
                }
        }
    }
    private struct TintKey: Equatable { let id: UUID; let url: URL?; let loading: Bool }
}

/// Keep keyboard access when controls are hidden by Zen Mode or the custom sidebar.
struct HiddenControlAnchor: View {
    let model: BrowserWindowModel

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .padding(.leading, SidebarMetrics.toggleLeading)
            .padding(.top, SidebarMetrics.navRowTop + SidebarMetrics.navRowHeight)
            .allowsHitTesting(false)
            .onChange(of: model.toolsMenu) {
                if model.toolsMenu == .button && !model.showsControl(.tools) { model.toolsMenu = .corner }
            }
            .wispPopover(isPresented: Binding(get: {
                model.showsDownloads && !model.showsControl(.downloads) && !model.isLockedOut && model.panicCover == nil
            }, set: { model.showsDownloads = $0 })) {
                DownloadsPanel(manager: .shared, settings: model.settings,
                               namesFiles: model.assistantMode(.downloadNames) != .off && model.assistantIsAvailable)
            }
    }
}
