import BrowserCore
import DesignSystem
import MediaControls
import PageTranslation
import Reader
import SwiftUI

/// The Reader and Translate buttons beside Shields (address pill or compact tab bar). Each shows only when
/// its feature is on and the page can use it, so most pages show neither.
struct PageToolButtons: View {
    let model: BrowserWindowModel

    var body: some View {
        if let tab = model.selectedTab, tab.url != nil {
            let buttons = model.addressPillButtons
            HStack(spacing: 0) {
                if buttons.translate {
                    translateButton
                }
                if buttons.reader {
                    let open = model.isReaderOpen
                    PageToolButton(systemName: open ? "text.page.fill" : "text.page", isActive: open,
                                   help: model.settings.shortcuts.hint(open ? "Hide Reader" : "Show Reader", for: .reader), action: model.toggleReader)
                        .accessibilityLabel(open ? "Hide Reader" : "Show Reader")
                }
            }
        }
    }

    @ViewBuilder
    private var translateButton: some View {
        switch model.selectedTranslationState {
        case .preparing, .translating:
            Button(action: model.showOriginalPage) {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .wispHelp("Translating… Click to stop")
            .accessibilityLabel("Stop translating")
        case .translated:
            PageToolButton(systemName: "translate", isActive: true, help: "Show original", action: model.showOriginalPage)
                .accessibilityLabel("Show original")
        case .idle, .failed:
            PageToolButton(systemName: "translate", isActive: false, help: "Translate this page",
                           action: model.translatePage)
                .accessibilityLabel("Translate this page")
        }
    }
}

extension BrowserWindowModel {
    var showsTranslateButton: Bool {
        guard isEnabled(.translate) else { return false }
        switch selectedTranslationState {
        case .idle, .failed: return canTranslateSelectedPage
        case .preparing, .translating, .translated: return true
        }
    }

    /// Which buttons sit over the address pill's end. At most `AddressPillButtons.limit`, so the site's name
    /// always has room: Shields first, then Translate and Reader (active ones before ones that are only
    /// available). Extensions aren't in the pill: they sit in the sidebar's bottom row (or the compact tab bar).
    var addressPillButtons: AddressPillButtons {
        var buttons = AddressPillButtons()
        guard let tab = selectedTab, tab.url != nil else { return buttons }
        buttons.shields = true
        var room = AddressPillButtons.limit - buttons.count
        var tools: [(isTranslate: Bool, isActive: Bool)] = []
        if showsTranslateButton {
            let active = switch selectedTranslationState {
            case .idle, .failed: false
            case .preparing, .translating, .translated: true
            }
            tools.append((true, active))
        }
        if isEnabled(.reader), tab.isReaderAvailable || isReaderOpen { tools.append((false, isReaderOpen)) }
        // Active tools first, then ones that are only available (a stable sort keeps Translate before Reader).
        for tool in tools.sorted(by: { $0.isActive && !$1.isActive }) where room > 0 {
            if tool.isTranslate { buttons.translate = true } else { buttons.reader = true }
            room -= 1
        }
        return buttons
    }
}

/// The buttons over the address pill's end (see `BrowserWindowModel.addressPillButtons`).
struct AddressPillButtons: Equatable {
    /// More than three and the site's name gets squeezed in a normal-width sidebar.
    static let limit = 3
    var translate = false
    var reader = false
    var shields = false

    var count: Int { (translate ? 1 : 0) + (reader ? 1 : 0) + (shields ? 1 : 0) }
}

/// A small icon button in the style of the Shields button.
private struct PageToolButton: View {
    let systemName: String
    let isActive: Bool
    let help: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.7)))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(help)
    }
}

/// The speaker on a tab that's playing sound (or muted). Click to mute or unmute it.
struct TabAudioButton: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    var size: CGFloat = 11
    @State private var hovering = false

    var body: some View {
        if model.isEnabled(.media), TabAudio.isSupported, tab.isAudible || tab.isMuted {
            Button { model.toggleMute(tab) } label: {
                Image(systemName: TabVolumeLevel.systemImage(volume: tab.volume, muted: tab.isMuted))
                    .font(.system(size: size, weight: .medium))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(tab.isMuted ? Color.secondary : Color.primary.opacity(0.75))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.primary.opacity(hovering ? 0.1 : 0)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .wispHelp(tab.isMuted ? "Unmute this tab" : tab.volume < 1
                ? "Mute this tab (at \(TabVolumeLevel.percent(tab.volume))). Right-click for volume." : "Mute this tab. Right-click for volume.")
            .accessibilityLabel(tab.isMuted ? "Unmute tab" : "Mute tab")
            .accessibilityValue(TabVolumeLevel.percent(tab.volume))
            .wispContextMenu { TabVolumeMenu(model: model, tab: tab) }
            .transition(.scale.combined(with: .opacity))
        }
    }
}

/// What's laid over the page for the page tools: Reader, a translation status chip, and short notes.
struct PageToolsOverlay: View {
    let model: BrowserWindowModel
    let tab: BrowserTab
    let isFocused: Bool

    var body: some View {
        ZStack(alignment: .bottom) {
            if let article = model.readerArticles[tab.id], let url = tab.url {
                let id = tab.id
                ReaderView(article: article, pageURL: url,
                           style: Binding(get: { model.readerStyle }, set: { model.readerStyle = $0 }),
                           summary: model.readerSummaries[id],
                           openLink: { model.openFromReader($0, tabID: id) },
                           close: { model.closeReader(for: id) })
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
            if let timeUp = model.timeUp, timeUp.tabID == tab.id {
                TimeUpOverlay(start: timeUp.start)
                    .transition(.opacity)
            }
            if isFocused {
                VStack(spacing: 8) {
                    if let chip = translationChip {
                        chip
                    }
                    if model.isZapping {
                        PageNoteChip(text: "Click anything to hide it", actionTitle: "Done", action: model.stopZapping)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if model.isPickingWatch {
                        PageNoteChip(text: model.livePickID == nil ? "Click a price or label to watch" : "Click text to pin in Live Tabs", actionTitle: "Cancel",
                                     action: model.stopWatchPick)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if model.offersTidyTabs {
                        PageNoteChip(text: "This Space is getting crowded.", actionTitle: "Tidy Tabs…",
                                     action: model.acceptTidyOffer, dismiss: model.dismissTidyOffer)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if let card = model.conveniencesIfMade?.citation {
                        CitationCard(model: model, card: card)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    ConvenienceChips(model: model, tab: tab)
                    DiscoveryChip(model: model, tab: tab)
                    if let note = model.pageToolNote {
                        PageNoteChip(text: note)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    private var translationChip: AnyView? {
        switch model.selectedTranslationState {
        case .idle, .preparing: return nil
        case .translating(let progress):
            let text = progress > 0 ? "Translating… \(Int(progress * 100))%" : "Translating…"
            return AnyView(PageNoteChip(text: text, actionTitle: "Stop", action: model.showOriginalPage))
        case .translated(let from, _):
            let name = Locale.current.localizedString(forLanguageCode: from.languageCode?.identifier ?? "") ?? "another language"
            return AnyView(PageNoteChip(text: "Translated from \(name)", actionTitle: "Show original",
                                        action: model.showOriginalPage))
        case .failed(let message):
            return AnyView(PageNoteChip(text: message, actionTitle: "Try again", action: model.translatePage))
        }
    }
}

/// A short message in a floating pill, with an optional action.
private struct PageNoteChip: View {
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?
    /// Shows a close button when set.
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.wispPillAction)
            }
            if let dismiss {
                WispPillCloseButton(help: "Not now", action: dismiss)
            }
        }
        .wispPagePill(trailing: actionTitle == nil && dismiss == nil ? 14 : 8)
        .accessibilityElement(children: .combine)
    }
}
