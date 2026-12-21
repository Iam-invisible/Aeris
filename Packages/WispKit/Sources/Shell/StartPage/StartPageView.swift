import BrowserCore
import DesignSystem
import SwiftUI

/// An empty pane keeps search anchored while shortcuts, place tools and widgets scroll below it.
struct StartPageView: View {
    let model: BrowserWindowModel
    let hostsSearch: Bool
    @Environment(\.wispPaper) private var paper
    @Environment(\.colorScheme) private var scheme

    private var place: SpacePlace { paper?.place ?? .everyday }
    private var desk: Bool { place != .everyday && !model.isPrivate }
    private var sage: Bool { !desk && model.currentSpace?.color == .sage && !model.isPrivate }
    private var dashboard: Bool { !model.settings.settings.polish.widgets.isEmpty && model.canUseBoards }
    private var wallpaper: UUID? { model.isPrivate ? nil : model.settings.settings.polish.wallpaper }
    private var hidesTiles: Bool {
        hostsSearch && model.commandBarIsInline && (!model.commandSuggestions.isEmpty || model.commandBar.isAnswering)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let compact = dashboard || size.height < 710 || size.width < 745
            let inset: CGFloat = size.width < 500 ? 16 : 32
            let margin: CGFloat = place == .study && size.width > 540 ? 64 : 0
            let leading = desk ? margin + inset : inset
            let width = max(1, size.width - leading - inset)
            let top = dashboard ? 36 : min(210, max(44, size.height * (compact || desk ? 0.105 : 0.15)))
            ZStack(alignment: .top) {
                backdrop(margin: margin, compact: compact)
                    .contentShape(Rectangle())
                    .onTapGesture { if !model.commandBar.isPresented { model.presentCommandBar(.newTab) } }
                VStack(alignment: desk ? .leading : .center, spacing: 0) {
                    if desk {
                        PlaceStartHeader(model: model, place: place)
                    } else {
                        WelcomeHeading(isPrivate: model.isPrivate, compact: compact)
                    }
                    searchSlot(sage: sage)
                        .frame(width: min(600, width), height: CommandBarPanel.fieldHeight)
                        .padding(.top, compact ? 18 : 26)
                        .zIndex(2)
                    ScrollView {
                        VStack(alignment: desk ? .leading : .center, spacing: compact ? 14 : 19) {
                            if desk { PlaceDesk(model: model, place: place, width: min(760, width)) }
                            StartPageTiles(model: model, width: min(700, width))
                            if dashboard {
                                StartWidgets(model: model)
                            } else if sage {
                                WindowSummary(model: model)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background {
                                        if compact || wallpaper != nil {
                                            Capsule().fill(scheme == .dark ? Color.black.opacity(0.42) : Color.white.opacity(0.65))
                                        }
                                    }
                            }
                            if hostsSearch && !model.isPrivate {
                                if model.settings.settings.showsSetupTip {
                                    SetupTip(settings: model.settings) { model.showAppPage(.settings, pane: .importing) }
                                } else {
                                    StartPageHintNote(model: model)
                                        .frame(maxWidth: 660)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: desk ? .leading : .center)
                        .padding(.top, compact ? 20 : 30)
                        .padding(.bottom, 32)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.never)
                    .opacity(hidesTiles ? 0 : 1)
                    .allowsHitTesting(!hidesTiles)
                    .accessibilityHidden(hidesTiles)
                }
                .padding(.top, top)
                .padding(.leading, leading)
                .padding(.trailing, inset)
            }
        }
        .overlay(alignment: .topTrailing) {
            if hostsSearch && !model.isPrivate {
                HStack(spacing: 8) {
                    if model.assistantMode(.compareTabs) != .off {
                        Button { model.researchTabs() } label: {
                            Image(systemName: "sparkles").frame(width: 34, height: 34).contentShape(Circle())
                        }
                        .buttonStyle(.plain).wispSurface(in: Circle())
                        .accessibilityLabel("Ask across tabs").wispHelp("Ask across tabs")
                    }
                    Button { model.showAppPage(.settings, pane: .appearance) } label: {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .medium))
                            .frame(width: 34, height: 34).contentShape(Circle())
                    }
                    .buttonStyle(.plain).wispSurface(in: Circle())
                    .accessibilityLabel("Customize start page")
                    .wispHelp("Customize start page")
                }.padding(16)
            }
        }
    }

    @ViewBuilder private func backdrop(margin: CGFloat, compact: Bool) -> some View {
        if let wallpaper {
            ZStack {
                paper?.sheet(scheme) ?? Color(nsColor: .windowBackgroundColor)
                StartWallpaper(id: wallpaper)
            }
        } else if desk, let paper {
            ZStack {
                paper.sheet(scheme)
                WispPaperPattern(paper: paper, marginX: margin > 0 ? margin : nil, firstRule: 58)
            }
        } else {
            LakeBackdrop(tint: sage ? .clear : model.theme.bottom, compact: compact && !dashboard)
                .overlay {
                    if dashboard {
                        LinearGradient(colors: [.clear, (scheme == .dark ? Color.black : Color.white).opacity(0.24)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }
        }
    }

    @ViewBuilder
    private func searchSlot(sage: Bool) -> some View {
        if hostsSearch, model.commandBarIsInline {
            // Same spot and shape as the pill, so opening search looks like the pill coming alive.
            Color.clear.overlay(alignment: .top) {
                CommandBarPanel(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
        } else {
            StartSearchPill(keys: model.settings.shortcuts.keys(for: .newTab), paper: paper, sage: sage) {
                model.presentCommandBar(.newTab)
            }
            .transition(.opacity)
        }
    }
}

/// The search field's resting state: a wide pill that opens the search bar in its place. On lined paper it's an
/// index card with an inked edge; on graph paper a prompt.
private struct StartSearchPill: View {
    let keys: String?
    let paper: WispPaper?
    /// Sage's pill: the shortcut on a black (light) or pale-sage (dark) pill, like the design's buttons.
    var sage = false
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if paper?.place == .dev {
                    Text("›").font(.system(size: 17, weight: .medium, design: .monospaced))
                    Text("Search, !mdn, !gh, or type / for tools")
                        .font(.system(size: 14, design: .monospaced)).lineLimit(1)
                } else {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .regular))
                    Text("Search or enter an address")
                        .font(.system(size: 16)).lineLimit(1).minimumScaleFactor(0.78)
                }
                Spacer(minLength: 4)
                if let keys, sage {
                    let pill = WispSage.pill(scheme)
                    Text(keys)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(pill.text)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(pill.fill))
                } else if let keys {
                    Text(keys)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
            }
            .foregroundStyle(.primary.opacity(0.64))
            .padding(.leading, 20)
            .padding(.trailing, sage ? 13 : 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { background }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityLabel("Search, open a site, or type slash for tools")
    }

    @ViewBuilder
    private var background: some View {
        if let paper, paper.place == .study {
            // An index card: paper, an inked edge and a hard shadow that grows a little on hover. No blur.
            let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
            let ink = Color.primary.opacity(scheme == .dark ? 0.55 : 0.9)
            ZStack {
                shape.fill(ink).offset(x: hovering ? 4 : 3, y: hovering ? 4 : 3)
                shape.fill(paper.sheet(scheme).mix(with: .white, by: scheme == .dark ? 0.04 : 0.5))
                shape.strokeBorder(ink, lineWidth: 1.5)
            }
        } else if let paper, paper.place == .dev {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(scheme == .dark ? Color.white.opacity(hovering ? 0.08 : 0.06) : Color.white.opacity(0.9))
                .overlay { shape.strokeBorder(Color.primary.opacity(hovering ? 0.22 : 0.14), lineWidth: 1) }
        } else {
            // The command bar's capsule, so opening search is the same shape coming alive.
            let shape = CommandBarPanel.fieldShape
            shape.fill(.clear)
                .wispSurface(in: shape)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.white.opacity(hovering ? 0.55 : 0.16), lineWidth: 1))
                .wispShadow(radius: hovering ? 19 : 13, y: hovering ? 7 : 4, opacity: hovering ? 0.13 : 0.08)
        }
    }
}
