import BrowserCore
import DesignSystem
import SwiftUI

/// One mod as a picture card: its scene, which comes alive under the pointer (or while its sample plays), its name,
/// a line and Get. Sounds have a play button on the picture. The picture and the words open its page.
struct ModCard: View {
    let mod: Mod
    let actions: ModStoreActions
    let isInstalling: Bool
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let playing = actions.isPlaying(mod)
        VStack(alignment: .leading, spacing: 10) {
            Button { actions.open(mod) } label: {
                ZStack {
                    ModSceneBackdrop(mod: mod)
                    ModScene(mod: mod, isLive: hovering || playing)
                        .scaleEffect(hovering && motion.allowsAmbientMotion ? 1.035 : 1)
                }
                .aspectRatio(1.6, contentMode: .fit)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
                .contentShape(shape)
            }
            .buttonStyle(ModPressStyle(depth: 0.98))
            .accessibilityLabel("\(mod.title). \(mod.summary)")
            .accessibilityHint("Shows details")
            .overlay(alignment: .bottomLeading) {
                if mod.isSound { ModPlayBadge(mod: mod, actions: actions).padding(10) }
            }
            .wispShadow(radius: 12, y: 5, opacity: hovering ? 0.16 : 0)
            HStack(alignment: .center, spacing: 8) {
                Button { actions.open(mod) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mod.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text(mod.summary)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(2, reservesSpace: true)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false) // the picture is the same button
                .accessibilityHidden(true)
                ModGetButton(mod: mod, actions: actions, isInstalling: isInstalling)
            }
        }
        .offset(y: hovering && motion.allowsAmbientMotion ? -3 : 0)
        .onHover { hovering = $0 }
        .animation(motion.animation, value: hovering)
        .modMenu(mod, actions: actions)
        .accessibilityElement(children: .contain)
    }
}

/// The round play button on a sound's picture.
struct ModPlayBadge: View {
    let mod: Mod
    let actions: ModStoreActions
    var size: CGFloat = 30

    var body: some View {
        let playing = actions.isPlaying(mod)
        Button { actions.listen(mod) } label: {
            Image(systemName: playing ? "stop.fill" : "play.fill")
                .font(.system(size: size * 0.38, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(WispPalette.paper)
                .frame(width: size, height: size)
                .background(Circle().fill(WispPalette.ink))
                .overlay(Circle().strokeBorder(WispPalette.paper.opacity(0.25), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(ModPressStyle(depth: 0.88))
        .wispHelp(playing ? "Stop" : "Listen")
        .accessibilityLabel(playing ? "Stop \(mod.title)" : "Listen to \(mod.title)")
    }
}

/// A shelf that scrolls sideways: a title, its line, See All, and arrows that move it by a few cards.
struct ModShelf<Item: Identifiable, Card: View>: View where Item.ID == String {
    let title: String
    let subtitle: String
    let items: [Item]
    let cardWidth: CGFloat
    var seeAll: (() -> Void)?
    @ViewBuilder let card: (Item) -> Card
    @State private var position: String?
    /// Cards that fit in the shelf, for the arrows' step.
    @State private var fits = 3
    @Environment(\.wispMotion) private var motion

    private let spacing: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                ModSectionTitle(title, subtitle: subtitle)
                Spacer(minLength: 8)
                if let seeAll {
                    Button("See All", action: seeAll).buttonStyle(.wispLink).padding(.trailing, 4)
                }
                if items.count > fits {
                    IconButton("chevron.left", help: "Back", size: 26, isEnabled: first > 0) { move(-1) }
                    IconButton("chevron.right", help: "More", size: 26, isEnabled: first < items.count - fits) { move(1) }
                }
            }
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: spacing) {
                    ForEach(items) { card($0).frame(width: cardWidth) }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position, anchor: .leading)
            .scrollIndicators(.never)
            .scrollClipDisabled() // cards lift and cast a shadow under the pointer
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width in
                fits = max(Int((width + spacing) / (cardWidth + spacing)), 1)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var first: Int { items.firstIndex { $0.id == position } ?? 0 }

    private func move(_ direction: Int) {
        let target = min(max(first + direction * fits, 0), max(items.count - fits, 0))
        withMotion(motion) { position = items[target].id }
    }
}

/// A section's title and the line under it.
struct ModSectionTitle: View {
    let title: String
    let subtitle: String?

    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// Every mod of a page in a grid of picture cards.
struct ModCardGrid: View {
    let mods: [Mod]
    let actions: ModStoreActions
    let installing: Set<String>

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 18, alignment: .top)], alignment: .leading, spacing: 26) {
            ForEach(mods) { ModCard(mod: $0, actions: actions, isInstalling: installing.contains($0.id)) }
        }
    }
}

/// A collection: three of its mods' pictures fanned like a hand of cards (wider under the pointer), its name and line.
struct ModCollectionCard: View {
    let collection: ModCollection
    let open: () -> Void
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                fan
                    .frame(maxWidth: .infinity)
                    .frame(height: 176)
                VStack(alignment: .leading, spacing: 3) {
                    Text(collection.title)
                        .wispTitleFont(17)
                        .lineLimit(1)
                    Text(collection.subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2, reservesSpace: true)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .background(shape.fill(Color.primary.opacity(hovering ? 0.06 : 0.04)))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(ModPressStyle(depth: 0.98))
        .onHover { hovering = $0 }
        .animation(motion.animation, value: hovering)
        .accessibilityLabel("\(collection.title). \(collection.subtitle)")
    }

    private var fan: some View {
        let mods = Array(collection.mods.prefix(3))
        let open = hovering && motion.allowsAmbientMotion
        // The first mod lies on top, in the middle; the other two fan out behind it.
        return ZStack {
            ForEach(Array(mods.enumerated().reversed()), id: \.element.id) { index, mod in
                let side: CGFloat = [0, -1, 1][index]
                ZStack {
                    Color(nsColor: .windowBackgroundColor)
                    ModSceneBackdrop(mod: mod)
                    ModScene(mod: mod, isLive: hovering && index == 0)
                }
                .frame(width: 168, height: 105)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
                .wispShadow(radius: 8, y: 4, opacity: 0.2)
                .scaleEffect(index == 0 ? 1 : 0.86)
                .rotationEffect(.degrees(side * (open ? 9 : 6)))
                .offset(x: side * (open ? 88 : 66), y: index == 0 ? (open ? -3 : 0) : 5)
            }
        }
    }
}

/// Discover's soundboard: every click, key and chime as a pad. Tap one to hear it, right there.
struct ModSoundboard: View {
    let actions: ModStoreActions
    let seeAll: (ModKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ModSectionTitle("Soundboard", subtitle: "Tap a pad to hear it. No need to get it first.")
            VStack(alignment: .leading, spacing: 16) {
                row(.browserSounds, "When tabs open and close")
                row(.keyboardSounds, "When you type")
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
        }
    }

    private func row(_ kind: ModKind, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("See All") { seeAll(kind) }.buttonStyle(.wispLink).font(.system(size: 12))
                    .accessibilityLabel("See all \(kind.displayName.lowercased())")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 10)], spacing: 10) {
                ForEach(ModCatalog.mods(of: kind)) { ModSoundPad(mod: $0, actions: actions) }
            }
        }
    }
}

/// One pad: lit, with bars bouncing, while its sample plays. Its name opens the mod's page.
private struct ModSoundPad: View {
    let mod: Mod
    let actions: ModStoreActions
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let playing = actions.isPlaying(mod)
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        Button { actions.listen(mod) } label: {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .leading) {
                    if playing {
                        SoundBars()
                    } else {
                        Image(systemName: mod.symbol).font(.system(size: 18, weight: .regular))
                    }
                }
                .frame(height: 22)
                Text(mod.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(playing ? WispPalette.paper : WispPalette.ink)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(playing ? AnyShapeStyle(WispPalette.ink) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.11 : 0.065))))
            .contentShape(shape)
        }
        .buttonStyle(ModPressStyle(depth: 0.95))
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { actions.open(mod) } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(playing ? WispPalette.paper : WispPalette.ink)
                        .padding(10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .wispHelp("About \(mod.title)")
                .accessibilityLabel("About \(mod.title)")
            }
        }
        .onHover { hovering = $0 }
        .animation(motion.animation, value: playing)
        .modMenu(mod, actions: actions)
        .accessibilityLabel(playing ? "Stop \(mod.title)" : "Listen to \(mod.title)")
    }
}

/// Five bars bouncing while a sample plays (still with motion off).
private struct SoundBars: View {
    @Environment(\.wispMotion) private var motion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !motion.allowsAmbientMotion)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { i in
                    Capsule().frame(width: 3.5, height: 6 + 15 * abs(sin(t * (4 + Double(i) * 0.9) + Double(i) * 1.3)))
                }
            }
            .frame(height: 22)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// A mod's right-click menu, the same on its row, card and pad.
    func modMenu(_ mod: Mod, actions: ModStoreActions) -> some View {
        wispContextMenu {
            Button("Show Details") { actions.open(mod) }
            if mod.isSound { Button(actions.isPlaying(mod) ? "Stop" : "Listen") { actions.listen(mod) } }
            if actions.isInstalled(mod), mod.feature != nil {
                Button("Open Settings") { actions.openTool(mod) }
                Button("Uninstall") { actions.uninstall(mod) }
            } else if actions.isInstalled(mod) {
                Button(actions.isOn(mod) ? "Turn Off" : "Turn On") { actions.setOn(mod, !actions.isOn(mod)) }
                Button("Uninstall") { actions.uninstall(mod) }
            } else {
                Button("Get") { actions.install(mod) }
            }
        }
    }
}
