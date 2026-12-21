import BrowserCore
import DesignSystem
import SwiftUI

/// Setup ▸ "Pick your tools": Just browsing, Student, Work, and Music & games as cards (pick any; Just browsing is
/// none), then every tool one by one for people who want to choose. Picks write straight to settings, and the
/// Mods store shows the same tools afterwards.
///
/// Why packs up front: a long list of switches asks a new person to understand every feature before they've used
/// one. A pack is one decision about who you are; the list is still there, folded away.
struct ToolsStep: View {
    let settings: SettingsStore
    @State private var showsEveryTool = false
    @Environment(\.wispMotion) private var motion

    private static let assistantAvailable: Bool = {
        if #available(macOS 26, *) { return true }
        return false
    }()

    var body: some View {
        let current = settings.settings
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                PackCard(title: "Just browsing",
                         detail: "Reader, dark mode for websites, Translate, Screenshots and Bangs. Everyone gets these.",
                         symbols: ModPack.everyday.map(\.systemImage), isOn: current.chosenPacks.isEmpty) {
                    update { $0.chooseNoPacks() }
                }
                ForEach(ModPack.allCases) { pack in
                    let chosen = current.isChosen(pack)
                    PackCard(title: pack.title, detail: pack.detail, symbols: pack.mods.map(\.symbol), isOn: chosen) {
                        update { $0.choose(pack, !chosen) }
                    }
                }
            }
            Text("Pick as many as you like. Every pack comes with the everyday tools.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                withMotion(motion) { showsEveryTool.toggle() }
            } label: {
                Label("Choose tools one by one", systemImage: showsEveryTool ? "chevron.down" : "chevron.right")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.wispLink)
            .accessibilityValue(showsEveryTool ? "Shown" : "Hidden")
            if showsEveryTool { everyTool(current) }
        }
    }

    private func everyTool(_ current: BrowserSettings) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(ModToolGroup.allCases) { group in
                SetupGroup(title: group.displayName) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(group.features.filter { ($0 != .assistant && $0 != .askBar) || Self.assistantAvailable }) { feature in
                            FeatureToggle(settings: settings, feature: feature)
                            if feature == .darkMode, current.isEnabled(.darkMode) {
                                WispMenuPicker("Make websites dark", selection: settings.binding(\.darkPages),
                                               options: Array(DarkPagesMode.allCases)) { $0.displayName }
                                    .frame(maxWidth: 380)
                                    .padding(.leading, 30)
                            }
                            if feature == .notes, current.isEnabled(.notes) {
                                Toggle("Keep clipboard history (until you quit)", isOn: settings.binding(\.clipboardHistory))
                                    .toggleStyle(.wispCheckbox)
                                    .padding(.leading, 30)
                            }
                        }
                    }
                }
            }
            Text("Tools you turn off lose their menus and buttons and use no memory.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .transition(.opacity)
    }

    private func update(_ change: (inout BrowserSettings) -> Void) {
        withMotion(settings.settings.motion) { settings.update(change) }
    }
}

/// One pack: its name, what's in it, its tools' symbols, and a tick. Picked cards get an ink edge and shadow, like
/// the Places step's cards.
private struct PackCard: View {
    let title: String
    let detail: String
    let symbols: [String]
    let isOn: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let ink = Color.primary.opacity(scheme == .dark ? 0.6 : 0.9)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).wispTitleFont(18)
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(isOn ? AnyShapeStyle(ink) : AnyShapeStyle(.tertiary))
                }
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                Spacer(minLength: 12)
                HStack(spacing: 6) {
                    ForEach(Array(symbols.prefix(7).enumerated()), id: \.offset) { _, symbol in
                        Image(systemName: symbol)
                            .font(.system(size: 12))
                            .foregroundStyle(WispPalette.ink.opacity(0.75))
                            .frame(width: 26, height: 26)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
            .background(shape.fill(Color(nsColor: .textBackgroundColor)))
            .overlay { shape.strokeBorder(isOn ? ink : Color.primary.opacity(hovering ? 0.3 : 0.14), lineWidth: isOn ? 1.75 : 1) }
            .background { shape.fill(ink).offset(x: 4, y: 4).opacity(isOn ? 1 : 0) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityLabel("\(title): \(detail)")
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
    }
}
