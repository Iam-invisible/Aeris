import BrowserCore
import DesignSystem
import SwiftUI

/// One mod in the store's grid, like an app row in the App Store: a hairline above, the tile, name and a line,
/// and Get (or On/Off once installed) on the right. Clicking the row opens the product page.
struct ModRow: View {
    let mod: Mod
    let actions: ModStoreActions
    let isInstalling: Bool
    var showsUninstall = false
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 0) {
            WispDivider()
            HStack(alignment: .center, spacing: 12) {
                ModArtwork(mod: mod, size: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mod.title)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(mod.storeSubtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if showsUninstall {
                        Button("Uninstall") { actions.uninstall(mod) }
                            .buttonStyle(.wispLink)
                            .font(.system(size: 11.5))
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 6)
                ModGetButton(mod: mod, actions: actions, isInstalling: isInstalling)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.04 : 0))
                .padding(.vertical, 3))
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { actions.open(mod) }
        .modMenu(mod, actions: actions)
        .accessibilityElement(children: .contain)
        .wispHelp(mod.summary)
        .accessibilityLabel("\(mod.title). \(mod.summary)")
        .accessibilityAction(named: "Show details") { actions.open(mod) }
    }
}

/// The App Store's pill: GET → a ring that fills while installing → ON/OFF once a look is installed (click to flip
/// it), or OPEN once a tool is (its settings). The pill squeezes into the ring and back, and dips when pressed.
struct ModGetButton: View {
    let mod: Mod
    let actions: ModStoreActions
    let isInstalling: Bool
    var large = false
    /// The one thing to press here (the spotlight, a product page): GET is solid ink.
    var prominent = false

    var body: some View {
        let width: CGFloat = large ? 84 : 62
        let height: CGFloat = large ? 30 : 24
        ZStack {
            if isInstalling {
                InstallRing(size: height - 2)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    .accessibilityLabel("Installing \(mod.title)")
            } else if actions.isInstalled(mod), mod.feature != nil {
                Button { actions.openTool(mod) } label: { pill("OPEN", filled: false, width: width, height: height) }
                    .buttonStyle(ModPressStyle())
                    .wispHelp("Open \(mod.title) settings")
                    .accessibilityLabel("Open \(mod.title) settings")
            } else if actions.isInstalled(mod) {
                let on = actions.isOn(mod)
                Button { actions.setOn(mod, !on) } label: { pill(on ? "ON" : "OFF", filled: on, width: width, height: height) }
                    .buttonStyle(ModPressStyle())
                    .wispHelp(on ? "Turn \(mod.title) off" : "Turn \(mod.title) on")
                    .accessibilityLabel(mod.title)
                    .accessibilityValue(on ? "On" : "Off")
                    .accessibilityHint("Turns the mod on or off")
            } else {
                Button { actions.install(mod) } label: { pill("GET", filled: prominent, width: width, height: height) }
                    .buttonStyle(ModPressStyle())
                    .accessibilityLabel("Get \(mod.title)")
            }
        }
        .frame(width: width, height: height)
    }

    private func pill(_ title: String, filled: Bool, width: CGFloat, height: CGFloat) -> some View {
        Text(title)
            .font(.system(size: large ? 13 : 11.5, weight: .bold))
            .tracking(0.4)
            .contentTransition(.opacity)
            .foregroundStyle(filled ? WispPalette.paper : WispPalette.ink)
            .frame(width: width, height: height)
            .background(Capsule().fill(filled ? AnyShapeStyle(WispPalette.ink) : AnyShapeStyle(Color.primary.opacity(0.1))))
            .contentShape(Capsule())
    }
}

/// The ring that fills while a mod installs, with a small square in the middle like the App Store's.
private struct InstallRing: View {
    let size: CGFloat
    @State private var filled = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.14), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: filled ? 1 : 0.04)
                .stroke(WispPalette.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // Progress, not a flourish, so it's a steady line rather than the motion setting's spring.
                .animation(motion.allowsAmbientMotion ? .linear(duration: ModStoreActions.installBeat) : nil, value: filled)
            RoundedRectangle(cornerRadius: 1.5).fill(WispPalette.ink).frame(width: size * 0.28, height: size * 0.28)
        }
        .frame(width: size, height: size)
        .onAppear { filled = true }
    }
}

/// A button that dips a little while it's held, for the store's pills, cards and pads.
struct ModPressStyle: ButtonStyle {
    var depth: CGFloat = 0.94
    @Environment(\.wispMotion) private var motion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && motion.allowsAmbientMotion ? depth : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(motion.animation, value: configuration.isPressed)
    }
}

/// Plays a sample of a sound mod (or stops it).
struct ModListenButton: View {
    let mod: Mod
    let actions: ModStoreActions
    var compact = false

    var body: some View {
        let playing = actions.isPlaying(mod)
        Button { actions.listen(mod) } label: {
            Label(playing ? "Stop" : "Listen", systemImage: playing ? "stop.fill" : "play.fill")
                .labelStyle(compact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
                .font(.system(size: 11.5, weight: .medium))
        }
        .buttonStyle(.wispLink)
        .wispHelp(playing ? "Stop" : "Listen to a sample")
        .accessibilityLabel(playing ? "Stop \(mod.title)" : "Listen to \(mod.title)")
    }
}

/// Lets `ModListenButton` switch label styles.
struct AnyLabelStyle: LabelStyle {
    private let make: (Configuration) -> AnyView

    init<S: LabelStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

/// A mod's tile: its symbol in ink on a neutral square, or for filters a tiny page with the filter on it, and for
/// Spotify themes a tiny web player in the theme's colors.
struct ModArtwork: View {
    let mod: Mod
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        ZStack {
            shape.fill(Color.primary.opacity(0.06))
            if mod.kind == .filter {
                ModFilterSample(id: mod.id)
                    .padding(size * 0.14)
            } else if let scheme = mod.spotifyScheme {
                SpotifyThemeSample(scheme: scheme, flair: mod.spotifyFlair)
                    .padding(size * 0.12)
            } else {
                Image(systemName: mod.symbol)
                    .font(.system(size: size * 0.4, weight: .regular))
                    .foregroundStyle(WispPalette.ink)
            }
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// A miniature page (a photo and two lines of text) with SwiftUI's nearest match to the filter's CSS.
struct ModFilterSample: View {
    let id: String

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let pad = w * 0.1
            let inner = w - pad * 2
            VStack(alignment: .leading, spacing: w * 0.07) {
                // A muted little landscape, so the filter has a photo to change (color is the point here).
                ZStack(alignment: .bottom) {
                    Color(red: 0.72, green: 0.82, blue: 0.9)
                    Circle().fill(Color(red: 0.96, green: 0.8, blue: 0.45))
                        .frame(width: inner * 0.18)
                        .offset(x: inner * 0.2, y: -inner * 0.3)
                    Ellipse().fill(Color(red: 0.5, green: 0.64, blue: 0.5))
                        .frame(width: inner * 1.2, height: inner * 0.32)
                        .offset(y: inner * 0.12)
                }
                .frame(width: inner, height: inner * 0.55)
                .clipShape(RoundedRectangle(cornerRadius: w * 0.06, style: .continuous))
                Capsule().fill(Color.black.opacity(0.55)).frame(width: inner * 0.85, height: w * 0.07)
                Capsule().fill(Color.black.opacity(0.3)).frame(width: inner * 0.55, height: w * 0.07)
            }
            .padding(pad)
            .frame(width: w, height: proxy.size.height, alignment: .topLeading)
            .background(Color.white)
            .modifier(FilterLook(id: id))
            .clipShape(RoundedRectangle(cornerRadius: w * 0.12, style: .continuous))
        }
    }
}

struct FilterLook: ViewModifier {
    let id: String

    func body(content: Content) -> some View {
        switch id {
        case "filter.warm":
            content.colorMultiply(Color(red: 1, green: 0.92, blue: 0.8)).saturation(0.9)
        case "filter.dim":
            content.brightness(-0.2).contrast(0.96)
        case "filter.grayscale":
            content.grayscale(1)
        case "filter.retro":
            content.contrast(1.06).saturation(1.1).overlay(ScanLines())
        case "filter.neon":
            content.hueRotation(.degrees(-25)).saturation(1.4).contrast(1.05)
        case "filter.sepia":
            content.saturation(0.25).colorMultiply(Color(red: 1, green: 0.88, blue: 0.7)).contrast(0.95)
        case "filter.highContrast":
            content.contrast(1.3).saturation(1.1)
        case "filter.quickDark":
            content.colorInvert().hueRotation(.degrees(180)).brightness(0.04)
        case "filter.moonlight":
            content.saturation(0.6).colorMultiply(Color(red: 0.78, green: 0.86, blue: 1)).brightness(-0.06)
        case "filter.terminal":
            content.grayscale(1).colorMultiply(Color(red: 0.45, green: 1, blue: 0.55)).brightness(-0.06)
        case "filter.pastel":
            content.saturation(0.6).contrast(0.88).brightness(0.04)
        default:
            content
        }
    }
}

private struct ScanLines: View {
    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 0
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.18)))
                y += 3
            }
        }
        .overlay(EllipticalGradient(colors: [.clear, .black.opacity(0.35)], center: .center, startRadiusFraction: 0.3, endRadiusFraction: 0.75))
        .allowsHitTesting(false)
    }
}

extension Mod {
    /// Sound mods get a Listen button and a waveform.
    var isSound: Bool { kind == .browserSounds || kind == .keyboardSounds || kind == .ambience }

    /// The short line under a row's name, like an app's category: the site for page styles, else the kind.
    var storeSubtitle: String {
        if let group = toolGroup { return group.displayName }
        return kind == .pageStyle ? worksOn : kind.singularName
    }
}
