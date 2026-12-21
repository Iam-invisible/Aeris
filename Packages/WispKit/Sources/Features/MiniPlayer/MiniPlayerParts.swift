import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// The song's cover, or a quiet note while it loads.
struct CoverArt: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(Color.primary.opacity(0.08))
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.38, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Title over artist, one line each.
struct SongTitle: View {
    let song: NowPlaying
    var alignment: HorizontalAlignment = .leading
    var titleSize: CGFloat = 12
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(song.isAd ? "Advertisement" : song.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(tint)
            if !song.artist.isEmpty {
                Text(song.artist)
                    .font(.system(size: titleSize - 1))
                    .foregroundStyle(tint.opacity(0.68))
            }
        }
        .lineLimit(1)
        .wispHelp(song.artist.isEmpty ? song.title : "\(song.title) — \(song.artist)")
    }
}

/// A play, skip, shuffle or repeat button: just the glyph, brighter under the pointer.
struct TransportButton: View {
    let systemName: String
    let help: String
    var size: CGFloat = 12
    var tint: Color = .primary
    /// For shuffle and repeat: lit when on.
    var isOn: Bool?
    var isEnabled = true
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size + 14, height: size + 14)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if isOn == true { Circle().fill(tint).frame(width: 3, height: 3).offset(y: 1) }
                }
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint.opacity(!isEnabled ? 0.25 : isOn == false ? (hovering ? 0.7 : 0.4) : (hovering ? 1 : 0.82)))
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}

/// The song's progress as a thin line you can click or drag to jump around. Grows a little under the pointer.
/// It only redraws while the song plays.
struct PlaybackScrubber: View {
    let player: SpotifyPlayer
    var tint: Color = .primary
    var showsTimes = false
    @State private var dragFraction: Double?
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let song = player.nowPlaying
        let canSeek = (song?.duration ?? 0) > 0 && !(song?.isAd ?? true)
        TimelineView(.animation(minimumInterval: 0.5, paused: !(song?.isPlaying ?? false) || dragFraction != nil)) { context in
            let fraction = dragFraction ?? song?.progress(at: context.date) ?? 0
            VStack(spacing: 2) {
                GeometryReader { geometry in
                    let thick = hovering || dragFraction != nil
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.opacity(0.14))
                        Capsule().fill(tint.opacity(thick ? 0.9 : 0.62))
                            .frame(width: max(thick ? 5 : 3, geometry.size.width * fraction))
                    }
                    .frame(height: thick ? 5 : 3)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard canSeek else { return }
                            dragFraction = clamp(value.location.x / max(geometry.size.width, 1))
                        }
                        .onEnded { value in
                            guard canSeek else { return }
                            player.seek(toFraction: clamp(value.location.x / max(geometry.size.width, 1)))
                            dragFraction = nil
                        })
                }
                .frame(height: 12)
                if showsTimes, let song {
                    let elapsed = dragFraction.map { $0 * song.duration } ?? song.position(at: context.date)
                    HStack {
                        Text(PlaybackTime.text(elapsed))
                        Spacer()
                        Text(song.duration > 0 ? "-" + PlaybackTime.text(song.duration - elapsed) : "")
                    }
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(tint.opacity(0.55))
                }
            }
        }
        .onHover { inside in withMotion(motion) { hovering = inside && canSeek } }
        .accessibilityElement()
        .accessibilityLabel("Song position")
        .accessibilityValue(song.map { PlaybackTime.text($0.position(at: .now)) } ?? "")
        .accessibilityAdjustableAction { direction in
            guard let song, song.duration > 0 else { return }
            let step = direction == .increment ? 10.0 : -10.0
            player.seek(toFraction: (song.position(at: .now) + step) / song.duration)
        }
    }

    private func clamp(_ value: Double) -> Double { min(max(0, value), 1) }
}

/// Previous, play/pause and next in a row; shuffle and repeat at the ends when `withSwitches`.
struct TransportRow: View {
    let player: SpotifyPlayer
    var tint: Color = .primary
    var withSwitches = true
    /// The play button as a filled circle (Vinyl and Aura) rather than a bare glyph.
    var playDiameter: CGFloat = 32
    var playFill: Color = .primary
    var playGlyph: Color = .white

    var body: some View {
        let song = player.nowPlaying
        let canSkip = !(song?.isAd ?? false)
        HStack(spacing: 0) {
            if withSwitches {
                TransportButton(systemName: "shuffle", help: "Shuffle", size: 11, tint: tint,
                                isOn: song?.shuffling ?? false, isEnabled: canSkip) { player.toggleShuffle() }
                Spacer(minLength: 4)
            }
            TransportButton(systemName: "backward.fill", help: "Previous", size: 13, tint: tint, isEnabled: canSkip) {
                player.previous()
            }
            Button { player.playPause() } label: {
                Image(systemName: song?.isPlaying == true ? "pause.fill" : "play.fill")
                    .font(.system(size: playDiameter * 0.4, weight: .bold))
                    .contentTransition(.symbolEffect(.replace))
                    .foregroundStyle(playGlyph)
                    .offset(x: song?.isPlaying == true ? 0 : 1)
                    .frame(width: playDiameter, height: playDiameter)
                    .background(Circle().fill(playFill))
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, 8)
            .wispHelp(song?.isPlaying == true ? "Pause" : "Play")
            .accessibilityLabel(song?.isPlaying == true ? "Pause" : "Play")
            TransportButton(systemName: "forward.fill", help: "Next", size: 13, tint: tint, isEnabled: canSkip) {
                player.next()
            }
            if withSwitches {
                Spacer(minLength: 4)
                TransportButton(systemName: "repeat", help: "Repeat", size: 11, tint: tint,
                                isOn: song?.repeating ?? false, isEnabled: canSkip) { player.toggleRepeat() }
            }
        }
    }
}

/// Sinks a little while pressed.
struct PressableStyle: ButtonStyle {
    @Environment(\.wispMotion) private var motion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(motion.animation, value: configuration.isPressed)
    }
}

extension PaletteColor {
    /// As a SwiftUI color, scaled toward black by `dim` (0 keeps it, 1 is black).
    func color(dim: Double = 0) -> Color {
        Color(red: red * (1 - dim), green: green * (1 - dim), blue: blue * (1 - dim))
    }
}

/// Opens the full Spotify where the song is playing: the Spotify app (at the song), or the Spotify tab for the web
/// player. Drawn as Spotify's mark, so it reads as "go to Spotify" at a glance.
///
/// Why a button: clicking the cover did the same, but nobody guessed it. Music players put a small Spotify button
/// in the corner for exactly this. Why drawn: the app's icon can be swapped for any picture in Finder.
struct SpotifyButton: View {
    let player: SpotifyPlayer
    var size: CGFloat = 16
    @State private var hovering = false

    var body: some View {
        Button { player.openSpotify() } label: {
            SpotifyMark()
                .frame(width: size, height: size)
                .opacity(hovering ? 1 : 0.9)
                .scaleEffect(hovering ? 1.08 : 1)
                .frame(width: size + 8, height: size + 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .wispHelp(player.openHelp)
        .accessibilityLabel(player.openHelp)
    }
}

/// Spotify's mark: three arcs on a green disc.
private struct SpotifyMark: View {
    var body: some View {
        Canvas { context, size in
            let d = min(size.width, size.height)
            context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: d, height: d)),
                         with: .color(Color(red: 0.12, green: 0.84, blue: 0.38)))
            // Each arc: its height (fraction of d), width, and stroke, widest on top.
            let arcs: [(y: CGFloat, width: CGFloat, line: CGFloat)] = [(0.36, 0.60, 0.095), (0.52, 0.52, 0.08), (0.67, 0.42, 0.065)]
            for arc in arcs {
                var path = Path()
                let left = CGPoint(x: d * (0.5 - arc.width / 2), y: d * (arc.y + 0.02))
                let right = CGPoint(x: d * (0.5 + arc.width / 2), y: d * (arc.y + 0.06))
                path.move(to: left)
                path.addQuadCurve(to: right, control: CGPoint(x: d * 0.48, y: d * (arc.y - 0.07)))
                context.stroke(path, with: .color(.black),
                               style: StrokeStyle(lineWidth: d * arc.line, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
