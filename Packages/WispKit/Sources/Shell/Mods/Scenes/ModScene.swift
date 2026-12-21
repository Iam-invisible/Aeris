import BrowserCore
import DesignSystem
import SwiftUI

/// A mod's picture in the store: what it does, drawn and (while `isLive`) moving. Rain falls, keys go down, a price
/// drops, a filter sweeps over a page.
///
/// Why drawn and not shipped as images: it's a few lines of vector per mod, it follows light and dark, and a still
/// costs one drawing. Only live pictures run a clock (30 frames a second), and the store keeps that to the spotlight
/// in view, the card under the pointer and the open product page. With motion off, Reduce Motion or Lightweight
/// Mode they're all stills, drawn at the moment the effect shows best.
struct ModScene: View {
    let mod: Mod
    var isLive = false
    /// Filling the spotlight, with words on the left: a filter's line stays on the right.
    var isBanner = false
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispLightweight) private var lightweight
    @Environment(\.controlActiveState) private var windowState
    /// Where the clock stands while paused, and when it was last started, so a picture picks up where it stopped.
    @State private var elapsed = ScenePen.posterTime
    @State private var started: Date?

    var body: some View {
        let running = isLive && motion.allowsAmbientMotion && !lightweight && windowState != .inactive
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !running)) { timeline in
            picture(at: started.map { elapsed + max(timeline.date.timeIntervalSince($0), 0) } ?? elapsed)
        }
        .onChange(of: running, initial: true) { _, running in
            if running {
                started = .now
            } else if let begun = started {
                elapsed += Date.now.timeIntervalSince(begun)
                started = nil
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func picture(at t: Double) -> some View {
        switch mod.effect {
        case .filter:
            let sweep = sin((t - ScenePen.posterTime) * 0.8)
            ModFilterPage(id: mod.id, split: isBanner ? 0.7 + 0.22 * sweep : 0.5 + 0.42 * sweep, isBanner: isBanner)
        case .ambience(let kind):
            Canvas { context, size in AmbienceScenes.draw(kind, context, size, t, isBanner: isBanner) }
        case .spotifyTheme(let scheme, _):
            let sway = t - ScenePen.posterTime
            GeometryReader { proxy in
                let width = min(proxy.size.width * 0.74, proxy.size.height * 1.12)
                SpotifyThemeSample(scheme: scheme, flair: mod.spotifyFlair)
                    .frame(width: width, height: width * 0.72)
                    .clipShape(RoundedRectangle(cornerRadius: width * 0.045, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .rotation3DEffect(.degrees(sin(sway * 0.9) * 7), axis: (x: 0.25, y: 1, z: 0), perspective: 0.5)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        case .style: stage(t) { PageStyleScenes.draw(mod.id, $0) }
        case .tool(let feature): stage(t) { ToolScenes.draw(feature, $0) }
        case .browserSounds(let voice): stage(t) { SoundScenes.tabs(voice, $0) }
        case .keyboardSounds(let voice): stage(t) { SoundScenes.keyboard(voice, $0) }
        }
    }

    /// The 320 × 200 stage, as big as fits, standing on the bottom edge (windows run off it).
    private func stage(_ t: Double, draw: @escaping (ScenePen) -> Void) -> some View {
        Canvas { context, size in
            let scale = min(size.width / ScenePen.stage.width, size.height / ScenePen.stage.height)
            var context = context
            context.translateBy(x: (size.width - ScenePen.stage.width * scale) / 2, y: size.height - ScenePen.stage.height * scale)
            context.scaleBy(x: scale, y: scale)
            draw(ScenePen(context: context, t: t))
        }
    }
}

/// What a mod's picture sits on: nothing for scenery (it fills the space), the scheme's own colors for Spotify
/// themes, and a quiet neutral for everything else.
struct ModSceneBackdrop: View {
    let mod: Mod

    var body: some View {
        if let scheme = mod.spotifyScheme {
            let back = scheme.swiftUIColor("main"), lift = scheme.swiftUIColor("button")
            LinearGradient(colors: [back.mix(with: lift, by: 0.32), back.mix(with: lift, by: 0.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            LinearGradient(colors: [Color.primary.opacity(0.035), Color.primary.opacity(0.085)], startPoint: .top, endPoint: .bottom)
        }
    }
}

extension SpicetifyColorScheme {
    func swiftUIColor(_ key: String) -> Color {
        let rgb = color(key)
        return Color(red: Double(rgb.r) / 255, green: Double(rgb.g) / 255, blue: Double(rgb.b) / 255)
    }
}

extension Mod {
    /// Its picture is a place or a page that fills a wide banner, rather than an object standing in it.
    var sceneFillsBanner: Bool { kind == .ambience || kind == .filter }

    /// The appearance its picture needs for text on top: scenery is dark; Spotify themes are as dark as their colors.
    var sceneColorScheme: ColorScheme? {
        if kind == .ambience || kind == .filter { return .dark }
        guard let rgb = spotifyScheme?.color("main") else { return nil }
        return 0.299 * Double(rgb.r) + 0.587 * Double(rgb.g) + 0.114 * Double(rgb.b) < 140 ? .dark : .light
    }
}
