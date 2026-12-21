import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// The ⌘T / ⌘L command bar floating over the window.
struct CommandBarOverlay: View {
    let model: BrowserWindowModel

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color.black.opacity(0.10)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // With no tabs there's nothing behind the bar, so it stays.
                        if !model.store.tabs.isEmpty { model.dismissCommandBar() }
                    }
                CommandBarPanel(model: model)
                    .frame(width: min(660, proxy.size.width - 80))
                    .padding(.top, max(60, proxy.size.height * 0.16))
            }
        }
    }
}

/// The command bar itself: a glass capsule for the field (with a chip for the mode you've typed into) and, floating
/// just under it, a separate glass card of rows, like Spotlight on the Mac.
///
/// Why it looks like this: it's where every new tab starts, so it should feel as finished as the Mac's own search,
/// and carry Wisp's touches on top. The leading glyph mirrors the row Return will pick, the empty placeholder takes turns teaching /, ! and ?,
/// a gust of light crosses the rim when it opens or changes mode, and the lit row is liquid silver that glides
/// between rows. Everything that moves stops with motion off or Reduce Motion on.
struct CommandBarPanel: View {
    let model: BrowserWindowModel
    @State private var openedAt = Date()
    @State private var gusts = 0
    @State private var wake = 0
    @Environment(\.wispMotion) private var motion

    private static let fieldSize: CGFloat = 19
    static let fieldHeight: CGFloat = 56
    /// The field's outline: a capsule, like Spotlight's. The start page's search pill uses it too, so opening
    /// search is the same shape coming alive.
    static let fieldShape = Capsule(style: .continuous)
    /// The rows' card: rounder than a menu, like the Mac's own floating panels.
    private static let cardRadius: CGFloat = 24
    /// The space between the card's edge and the rows; the lit row's corners are the card's minus this, so the
    /// two curves run parallel.
    private static let rowInset: CGFloat = 8

    var body: some View {
        let suggestions = model.commandSuggestions
        let selected = min(model.commandBar.selectedIndex, max(suggestions.count - 1, 0))
        let current = model.settings.settings
        let asksInBar = model.asksInBar
        let asks = asksInBar || (current.assistantMode(.commandBarQuestions) != .off && model.chatIsAvailable)
        let answering = model.commandBar.isAnswering
        // The chat is only looked at once something was asked in the bar (looking makes it).
        let thinking = answering && model.assistantChat.isResponding
        let bangs = current.isEnabled(.bangs) ? current.customBangs : nil
        let lead = CommandBarLead.lead(for: model.commandBar.text, bangs: bangs, asks: asks)
        let isEmpty = model.commandBar.effectiveText.isEmpty
        let isNewTab = model.commandBar.mode == .newTab
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                CommandBarGlyph(suggestion: isEmpty || !suggestions.indices.contains(selected) ? nil : suggestions[selected],
                                model: model)
                ZStack(alignment: .leading) {
                    if isEmpty, isNewTab || answering {
                        CommandBarPlaceholder(prompts: answering ? ["Ask a follow-up"]
                                                : CommandBarPrompts.prompts(bangs: bangs != nil, asks: asks, asksInBar: asksInBar),
                                              openedAt: openedAt, fontSize: Self.fieldSize,
                                              still: asksInBar ? "Search, ask anything, or type / for tools"
                                                  : "Search, enter an address, or type / for tools")
                    }
                    CommandTextField(
                        text: model.commandBar.text,
                        completion: model.commandBar.completion,
                        placeholder: isNewTab || answering ? "" : "Enter address",
                        accessibilityLabel: answering ? "Ask a follow-up"
                            : isNewTab ? (asksInBar ? "Search, ask anything, or type / for tools"
                                                    : "Search, enter an address, or type / for tools") : "Enter address",
                        fontSize: Self.fieldSize,
                        onChange: { model.setCommandText($0, isDeletion: $1) },
                        onAcceptCompletion: { model.acceptCompletion() },
                        onMove: { model.moveCommandSelection($0) },
                        onSubmit: { _ in model.submitCommandBar() },
                        onCancel: {
                            if model.store.tabs.isEmpty { model.commandBar.text = "" } else { model.dismissCommandBar() }
                        }
                    )
                }
                if lead != .none {
                    CommandBarLeadChip(lead: lead)
                        .transition(.scale(scale: 0.7, anchor: .trailing).combined(with: .opacity))
                }
            }
            .padding(.leading, 20)
            .padding(.trailing, 16)
            .frame(height: Self.fieldHeight)
            .animation(motion.animation, value: lead)
            .wispSurface(in: Self.fieldShape)
            .overlay {
                // The glow is Ask in the bar's: it says the bar can answer, and stays lit while it does.
                if asksInBar {
                    CommandBarIdle(shape: Self.fieldShape, isActive: isEmpty, isThinking: thinking, wake: wake)
                }
            }
            .overlay { CommandBarRim(shape: Self.fieldShape, trigger: gusts) }
            .wispShadow(radius: 24, y: 8, opacity: 0.14)
            .onHover { if $0 { wake += 1 } }

            if !suggestions.isEmpty {
                CommandBarRows(model: model, suggestions: suggestions, selected: selected,
                               cardRadius: Self.cardRadius, inset: Self.rowInset)
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            } else if answering {
                CommandBarAnswerCard(model: model, chat: model.assistantChat, cardRadius: Self.cardRadius)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }
        }
        .animation(motion.animation, value: suggestions.isEmpty)
        .animation(motion.animation, value: answering)
        .onChange(of: lead) { gusts += 1 }
    }
}

/// The suggestions card under the bar. When it drops in, its rows slide in one after another; after that, rows change
/// in place as you type. One liquid-silver highlight glides between rows.
struct CommandBarRows: View {
    let model: BrowserWindowModel
    let suggestions: [CommandSuggestion]
    let selected: Int
    let cardRadius: CGFloat
    let inset: CGFloat
    @State private var appeared = false
    @State private var pointerX: CGFloat?
    /// Where the pointer was when the arrow keys last scrolled the list. Rows sliding under a still pointer don't count
    /// as pointing at them, or they'd steal the selection back.
    @State private var restingPointer: NSPoint?
    /// The row the pointer picked: it's already in view, so it never scrolls the list.
    @State private var hoveredIndex: Int?
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    /// Past this many rows ("/" lists every tool) the card scrolls. The half row says there's more.
    private static let mostRows = 9
    private static let scrollingHeight: CGFloat = 8.5 * 50

    var body: some View {
        Group {
            if suggestions.count > Self.mostRows {
                ScrollViewReader { scroller in
                    ScrollView(.vertical) { rows }
                        .scrollIndicators(.automatic)
                        .frame(height: Self.scrollingHeight)
                        .clipShape(RoundedRectangle(cornerRadius: cardRadius - inset, style: .continuous))
                        .onChange(of: selected) { _, index in
                            guard index != hoveredIndex, suggestions.indices.contains(index) else { return }
                            restingPointer = NSEvent.mouseLocation
                            hoveredIndex = nil
                            scroller.scrollTo(suggestions[index].id)
                        }
                }
            } else {
                rows
            }
        }
        .padding(inset)
        .wispSurface(cornerRadius: cardRadius)
        .wispShadow(radius: 28, y: 10, opacity: 0.16)
        .onAppear { appeared = true }
    }

    private var rows: some View {
        VStack(spacing: 2) {
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                SuggestionRow(suggestion: suggestion, isSelected: index == selected, model: model)
                    .anchorPreference(key: SuggestionRowBounds.self, value: .bounds) { [index: $0] }
                    .onTapGesture { model.perform(suggestion) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(index == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { model.perform(suggestion) }
                    .onHover { inside in
                        guard inside, restingPointer != NSEvent.mouseLocation else { return }
                        hoveredIndex = index
                        model.commandBar.selectedIndex = index
                    }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : -8)
                    .animation(motion.animation?.delay(Double(min(index, 8)) * 0.028), value: appeared)
            }
        }
        .backgroundPreferenceValue(SuggestionRowBounds.self) { bounds in
            GeometryReader { proxy in
                if let anchor = bounds[selected] {
                    let rect = proxy[anchor]
                    // The lit row's corners are the card's minus the inset, so the two curves run parallel.
                    let shape = RoundedRectangle(cornerRadius: cardRadius - inset, style: .continuous)
                    Group {
                        if sage {
                            // Sage: a soft sage band instead of the liquid silver.
                            shape.fill(WispSage.selection(scheme)).overlay(shape.strokeBorder(WispSage.edge(scheme)))
                        } else {
                            WispLiquidSilver(shape, pointer: pointerX.map { CGPoint(x: $0 - rect.minX, y: rect.height / 2) })
                        }
                    }
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .opacity(appeared ? 1 : 0)
                        .animation(motion.animation, value: rect)
                }
            }
        }
        .onContinuousHover { phase in
            if case .active(let point) = phase { pointerX = point.x } else { pointerX = nil }
        }
    }
}

struct SuggestionRow: View {
    let suggestion: CommandSuggestion
    let isSelected: Bool
    let model: BrowserWindowModel

    var body: some View {
        // Explicit ink, not .primary: inside Liquid Glass, semantic colors adapt to what's behind them and turned
        // dark on the lit silver row in dark mode.
        let ink = WispPalette.ink
        HStack(spacing: 11) {
            SuggestionIcon(suggestion: suggestion, model: model)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ink.opacity(isSelected ? 0.85 : 0.6))
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.22) : ink.opacity(0.06)))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    .foregroundStyle(ink)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11)).lineLimit(1).foregroundStyle(ink.opacity(0.55))
                }
            }
            Spacer(minLength: 8)
            // One that's off has nothing to pin yet; picking it turns it on.
            if case .tool(let tool, let status) = suggestion, status != .off {
                PinToolButton(model: model, tool: tool, isRevealed: isSelected)
            }
            Text(hint)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ink.opacity(isSelected ? 0.6 : 0.4))
            if isSelected, !isWaiting { ReturnKeycap() }
        }
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: subtitle == nil ? 40 : 48)
        .opacity(isWaiting ? 0.5 : 1)
        .contentShape(Rectangle())
    }

    /// A tool that can't run until a page is open: dimmed, with no Return key on it.
    private var isWaiting: Bool { if case .tool(_, .needsPage) = suggestion { true } else { false } }

    private var title: String {
        switch suggestion {
        case .open(let url): url.absoluteString.replacingOccurrences(of: "https://", with: "")
        case .search(let query, _): query
        case .switchToTab(let info): info.title
        case .page(_, let title, _): title
        case .searchSuggestion(let query, _): query
        case .bang(let bang, let query): query.isEmpty ? bang.name : query
        case .clipboard(let text): text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        case .ask(let question): question
        case .tool(let tool, _): tool.title
        case .answer(let answer): answer.result
        case .readPage(let match): match.title.isEmpty ? URLInputResolver.normalizedKey(match.url) : match.title
        }
    }

    private var subtitle: String? {
        switch suggestion {
        case .switchToTab(let info):
            [info.url.map(URLInputResolver.normalizedKey), info.spaceName.map { "in \($0)" }]
                .compactMap { $0 }.joined(separator: " · ")
        case .page(let url, _, _): URLInputResolver.normalizedKey(url)
        case .bang(let bang, _): "!\(bang.trigger) · \(bang.name)"
        case .tool(let tool, .off):
            // The Assistant is a choice of its own (it uses Apple Intelligence), so the row says it comes along.
            tool.requiredFeatures.contains(.assistant) && !model.isEnabled(.assistant)
                ? "Off · Also turns on the Assistant, which uses Apple Intelligence" : "Off · \(tool.subtitle)"
        case .tool(let tool, _): tool.subtitle
        case .answer(let answer): answer.detail
        case .readPage(let match): match.plainSnippet
        default: nil
        }
    }

    private var hint: String {
        switch suggestion {
        case .open: "Open"
        case .search(_, let engine): "Search \(engine.displayName)"
        case .switchToTab: "Switch to Tab"
        case .page(_, _, let source): source == .bookmark ? "Bookmark" : "History"
        case .searchSuggestion: "Search"
        case .bang(let bang, _): "Search \(bang.name)"
        case .clipboard: "Copy"
        case .ask: model.usesWorkflowPrefix ? "Workflow" : (model.commandBar.isAnswering ? "Ask follow-up" : "Ask Assistant")
        case .tool(_, .off): "Turn on"
        case .tool(_, .needsPage): "Open a page first"
        case .tool(let tool, .ready): tool.category.title
        case .answer(let answer): answer.copyText.isEmpty ? "" : "Copy"
        case .readPage: "Read before"
        }
    }
}

/// An AppKit text field so arrow keys, Return, Shift-Return and Escape are handled reliably, it focuses
/// (and selects its text) the moment it appears, and it can show an inline completion selected after the
/// typed text, so typing over it replaces it and Backspace removes it.
struct CommandTextField: NSViewRepresentable {
    var text: String
    var completion: String? = nil
    var placeholder: String
    /// What VoiceOver reads when the placeholder is drawn by SwiftUI instead (the new-tab bar's rotating lines).
    var accessibilityLabel: String? = nil
    var fontSize: CGFloat
    var onChange: (_ text: String, _ isDeletion: Bool) -> Void
    var onAcceptCompletion: () -> Void = {}
    var onMove: (Int) -> Void
    var onSubmit: (_ shift: Bool) -> Void
    var onCancel: () -> Void
    /// The keyboard went elsewhere (a click on the page).
    var onBlur: () -> Void = {}

    func makeNSView(context: Context) -> AutoFocusTextField {
        let field = AutoFocusTextField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: fontSize, weight: .regular)
        field.placeholderString = placeholder
        field.setAccessibilityLabel(accessibilityLabel)
        field.cell?.usesSingleLineMode = true
        field.cell?.lineBreakMode = .byTruncatingTail
        field.stringValue = text
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: AutoFocusTextField, context: Context) {
        context.coordinator.parent = self
        field.placeholderString = placeholder
        field.setAccessibilityLabel(accessibilityLabel)
        let display = text + (completion ?? "")
        guard field.stringValue != display else { return }
        field.stringValue = display
        if let editor = field.currentEditor() {
            let typedLength = (text as NSString).length
            editor.selectedRange = NSRange(location: typedLength, length: (display as NSString).length - typedLength)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CommandTextField

        init(parent: CommandTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let new = field.stringValue
            let old = parent.text
            let isDeletion = !(new.count > old.count && new.hasPrefix(old))
            parent.onChange(new, isDeletion)
        }

        func controlTextDidEndEditing(_ notification: Notification) { parent.onBlur() }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMove(-1)
            case #selector(NSResponder.moveDown(_:)):
                parent.onMove(1)
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit(NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false)
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
            case #selector(NSResponder.insertTab(_:)) where parent.completion != nil:
                parent.onAcceptCompletion()
                textView.moveToEndOfDocument(nil)
            case #selector(NSResponder.moveRight(_:)), #selector(NSResponder.moveToEndOfLine(_:)),
                 #selector(NSResponder.moveToEndOfDocument(_:)):
                // Accept the completion, then let the field move the caret as usual.
                if parent.completion != nil { parent.onAcceptCompletion() }
                return false
            default:
                return false
            }
            return true
        }
    }
}

/// Takes keyboard focus as soon as it's on screen; AppKit selects the existing text, ready to replace.
final class AutoFocusTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.makeFirstResponder(self)
    }
}
