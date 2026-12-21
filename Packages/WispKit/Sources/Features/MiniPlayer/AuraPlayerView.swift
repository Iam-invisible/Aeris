import BrowserCore
import DesignSystem
import SwiftUI

/// The aura look: the cover's own colors drift slowly behind the song while it plays, with Wisp's wind lines
/// over them. Stills when paused, and when motion is off or Reduce Motion is on.
struct AuraPlayerView: View {
    let player: SpotifyPlayer
    let song: NowPlaying
    @Environment(\.wispMotion) private var motion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { player.openSpotify() } label: {
                    CoverArt(image: player.artwork, size: 46, cornerRadius: 8)
                        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                }
                .buttonStyle(PressableStyle())
                .wispHelp(player.openHelp)
                SongTitle(song: song, titleSize: 13, tint: .white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SpotifyButton(player: player, size: 18)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .offset(x: 4, y: -4)
            }
            .fixedSize(horizontal: false, vertical: true)
            PlaybackScrubber(player: player, tint: .white, showsTimes: true)
                .padding(.top, 14)
            TransportRow(player: player, tint: .white, playDiameter: 34, playFill: .white, playGlyph: .black)
                .padding(.top, 2)
        }
        .padding(12)
        .background { AuraBackdrop(palette: player.palette, isMoving: song.isPlaying && motion.allowsAmbientMotion) }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }
}

/// A 3 × 3 mesh of the cover's colors whose inner points wander on slow, out-of-step waves, so it never
/// visibly loops. Three moments of the waves are drawn once and cross-faded by Core Animation.
private struct AuraBackdrop: View {
    let palette: [PaletteColor]
    let isMoving: Bool

    var body: some View {
        ZStack {
            // Moved by Core Animation, so the drift costs Wisp's main thread nothing (see LayerMotion.swift).
            DriftingMesh(frames: [points(at: 0), points(at: 7), points(at: 17)], colors: colors, isMoving: isMoving)
            WispStreamlines(tint: .white, count: 9, strength: 0.55)
            // Keeps white text readable on a light cover.
            LinearGradient(colors: [.black.opacity(0.3), .black.opacity(0.08), .black.opacity(0.42)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private var colors: [Color] {
        let base = palette.isEmpty
            ? [PaletteColor(red: 0.3, green: 0.32, blue: 0.38), PaletteColor(red: 0.16, green: 0.17, blue: 0.2),
               PaletteColor(red: 0.42, green: 0.4, blue: 0.46), PaletteColor(red: 0.22, green: 0.24, blue: 0.3)]
            : palette
        let pick = { (index: Int) in base[index % base.count] }
        // Darker toward the bottom, where the controls sit.
        return [pick(0).color(dim: 0.1), pick(1).color(dim: 0.15), pick(2).color(dim: 0.1),
                pick(3).color(dim: 0.25), pick(0).color(dim: 0.2), pick(1).color(dim: 0.3),
                pick(2).color(dim: 0.45), pick(3).color(dim: 0.5), pick(0).color(dim: 0.45)]
    }

    private func points(at time: TimeInterval) -> [SIMD2<Float>] {
        func wave(_ speed: Double, _ phase: Double, _ reach: Double) -> Float {
            Float(sin(time * speed + phase) * reach)
        }
        return [
            [0, 0], [0.5 + wave(0.41, 0, 0.18), 0], [1, 0],
            [0, 0.5 + wave(0.33, 1, 0.16)], [0.5 + wave(0.27, 2, 0.2), 0.5 + wave(0.31, 3, 0.2)],
            [1, 0.5 + wave(0.29, 4, 0.16)],
            [0, 1], [0.5 + wave(0.37, 5, 0.18), 1], [1, 1],
        ]
    }
}
