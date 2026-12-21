import BrowserCore
import DesignSystem
import SwiftUI

/// The top of Discover: a wide stage that turns through the day's mods, each with its picture moving behind its name
/// and Get. It moves on by itself every few seconds, waits while the pointer is on it, and steps with the arrows or
/// the dots.
///
/// Stays on one still slide when motion is off, with Reduce Motion or in Lightweight Mode, and stops altogether while
/// it's scrolled out of view or the window is in the background.
struct ModSpotlight: View {
    let mods: [Mod]
    let actions: ModStoreActions
    let installing: Set<String>
    @State private var index = 0
    /// Which way the last step went, so slides come in from that side.
    @State private var forward = true
    @State private var hovering = false
    @Environment(\.modStageInView) private var visible
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispLightweight) private var lightweight
    @Environment(\.controlActiveState) private var windowState

    private static let slideSeconds = 7.0

    private var turnsByItself: Bool {
        visible && !hovering && motion.allowsAmbientMotion && !lightweight && windowState != .inactive && mods.count > 1
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let mod = mods[min(index, mods.count - 1)]
        ZStack {
            GeometryReader { proxy in
                let textWidth = min(max(proxy.size.width * 0.4, 230), 380)
                Button { actions.open(mod) } label: {
                    ModSpotlightPicture(mod: mod, isLive: visible, forward: forward, textWidth: textWidth)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show \(mod.title)")
                    .id(mod.id)
                    .transition(.opacity)
                ModSpotlightWords(mod: mod, eyebrow: index == 0 ? "Today’s mod" : mod.kind.spotlightEyebrow, actions: actions,
                                  isInstalling: installing.contains(mod.id))
                    .frame(width: textWidth, alignment: .leading)
                    .padding(.leading, 34)
                    .frame(height: proxy.size.height)
                    .environment(\.colorScheme, mod.sceneColorScheme ?? systemScheme)
                    .id("words " + mod.id)
                    .transition(wordsChange)
            }
        }
        .frame(height: 330)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
        .overlay(alignment: .bottomTrailing) { controls(mod).padding(16) }
        .onHover { hovering = $0 }
        .task(id: Turn(index: index, running: turnsByItself)) {
            guard turnsByItself else { return }
            try? await Task.sleep(for: .seconds(Self.slideSeconds))
            if !Task.isCancelled { step(1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Spotlight")
        .accessibilityAction(named: "Next") { step(1) }
        .accessibilityAction(named: "Previous") { step(-1) }
    }

    /// The old words are gone before the new ones come in, so two names never lie on top of each other.
    private var wordsChange: AnyTransition {
        guard motion.allowsAmbientMotion else { return .identity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(x: forward ? 26 : -26)).animation(.easeOut(duration: 0.4).delay(0.16)),
                           removal: .opacity.animation(.easeOut(duration: 0.14)))
    }

    private struct Turn: Hashable { let index: Int, running: Bool }

    private func step(_ by: Int) { go(to: (index + by + mods.count) % mods.count, forward: by > 0) }

    private func go(to next: Int, forward: Bool) {
        guard next != index else { return }
        self.forward = forward
        withExpressiveMotion(motion) { index = next }
    }

    /// Arrows (while pointing at the stage) and a dot per slide; the current dot is a bar that fills until the next.
    private func controls(_ mod: Mod) -> some View {
        HStack(spacing: 10) {
            if hovering {
                HStack(spacing: 2) {
                    IconButton("chevron.left", help: "Previous", size: 24) { step(-1) }
                    IconButton("chevron.right", help: "Next", size: 24) { step(1) }
                }
                .transition(.opacity)
            }
            HStack(spacing: 6) {
                ForEach(mods.indices, id: \.self) { i in
                    Button { go(to: i, forward: i > index) } label: {
                        SpotlightDot(isCurrent: i == index, fills: turnsByItself, seconds: Self.slideSeconds)
                            .frame(height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mods[i].title)
                    .accessibilityAddTraits(i == index ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(.ultraThinMaterial).opacity(lightweight ? 0 : 1))
        .background(Capsule().fill(Color(nsColor: .windowBackgroundColor).opacity(lightweight ? 0.9 : 0)))
        .environment(\.colorScheme, mod.sceneColorScheme ?? systemScheme)
        .animation(motion.animation, value: hovering)
        .contentShape(Capsule()) // a near miss on a dot shouldn't open the mod
    }

    @Environment(\.colorScheme) private var systemScheme
}

/// One dot under the spotlight. The current one is a bar that fills over the slide's time.
private struct SpotlightDot: View {
    let isCurrent: Bool
    let fills: Bool
    let seconds: Double
    @State private var full = false

    var body: some View {
        Capsule()
            .fill(Color.primary.opacity(isCurrent ? 0.25 : 0.3))
            .frame(width: isCurrent ? 26 : 6, height: 6)
            .overlay(alignment: .leading) {
                if isCurrent {
                    Capsule().fill(Color.primary)
                        .frame(width: full || !fills ? 26 : 6)
                        // The slide's clock, so it runs evenly; it only exists while the spotlight turns by itself.
                        .animation(fills ? .linear(duration: seconds) : nil, value: full)
                        .onChange(of: fills, initial: true) { _, fills in
                            full = false
                            if fills { Task { @MainActor in full = true } }
                        }
                }
            }
    }
}

/// A slide's picture: the whole stage for scenery (darkened behind the words), the right side for everything else.
private struct ModSpotlightPicture: View {
    let mod: Mod
    let isLive: Bool
    let forward: Bool
    let textWidth: CGFloat
    @State private var arrived = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                if mod.sceneFillsBanner {
                    ModScene(mod: mod, isLive: isLive, isBanner: true)
                        .scaleEffect(arrived ? 1 : 1.05)
                    LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.42), location: 0.34),
                                           .init(color: .clear, location: 0.68)],
                                   startPoint: .leading, endPoint: .trailing)
                } else {
                    ModSceneBackdrop(mod: mod)
                    ModScene(mod: mod, isLive: isLive)
                        .padding(.top, 18)
                        .padding(.trailing, 14)
                        .frame(width: max(proxy.size.width - textWidth - 34, 0))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .offset(x: arrived ? 0 : forward ? 50 : -50)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onAppear { withExpressiveMotion(motion) { arrived = true } }
    }
}

/// A slide's words: what kind of pick it is, the mod's name, a line and Get.
private struct ModSpotlightWords: View {
    let mod: Mod
    let eyebrow: String
    let actions: ModStoreActions
    let isInstalling: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                Text(eyebrow)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(mod.title)
                    .wispDisplayFont(34)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(mod.summary)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.primary.opacity(0.78))
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .allowsHitTesting(false) // clicks go through to the picture, which opens the mod
            HStack(spacing: 14) {
                ModGetButton(mod: mod, actions: actions, isInstalling: isInstalling, large: true, prominent: true)
                if mod.isSound { ModListenButton(mod: mod, actions: actions) }
            }
            .padding(.top, 8)
        }
        .foregroundStyle(Color.primary)
    }
}

extension ModKind {
    /// The line over a spotlight slide's name.
    var spotlightEyebrow: String {
        switch self {
        case .pageStyle: "A page style to try"
        case .filter: "See the web differently"
        case .spotifyTheme: "Dress up Spotify"
        case .browserSounds: "Give your tabs a voice"
        case .keyboardSounds: "Make typing fun"
        case .ambience: "Something in the background"
        case .tool: "A tool worth having"
        }
    }
}
