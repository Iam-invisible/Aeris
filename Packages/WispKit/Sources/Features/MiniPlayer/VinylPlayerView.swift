import BrowserCore
import DesignSystem
import SwiftUI

/// The vinyl look: a small turntable. The record spins while the song plays (at its real 33⅓ rpm, and it rests
/// where it stopped, so it never jumps), the cover is the record's label, and the arm lifts off when paused
/// and creeps toward the middle as the song goes on.
struct VinylPlayerView: View {
    let player: SpotifyPlayer
    let song: NowPlaying

    var body: some View {
        VStack(spacing: 8) {
            TurntableDeck(player: player, song: song)
            SongTitle(song: song, alignment: .center, titleSize: 12.5)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 28)
                .overlay(alignment: .trailing) { SpotifyButton(player: player, size: 16) }
            PlaybackScrubber(player: player, showsTimes: true)
                .padding(.horizontal, 4)
            TransportRow(player: player, playDiameter: 30)
                .padding(.horizontal, 2)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.045)))
    }
}

private struct TurntableDeck: View {
    let player: SpotifyPlayer
    let song: NowPlaying
    @Environment(\.wispMotion) private var motion

    private static let record: CGFloat = 122
    /// The arm's pivot, in the 190 × 134 cluster.
    private static let pivot = CGPoint(x: 168, y: 18)
    private static let armLength: CGFloat = 96

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.1)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.02)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 1))
            ZStack(alignment: .topLeading) {
                Record(player: player, song: song, diameter: Self.record)
                    .offset(x: 6, y: 6)
                    .onTapGesture { player.playPause() }
                    .wispHelp(song.isPlaying ? "Pause" : "Play")
                Tonearm(length: Self.armLength)
                    .rotationEffect(.degrees(armAngle), anchor: UnitPoint(x: 0.5, y: 9 / (Self.armLength + 16)))
                    .offset(x: Self.pivot.x - 12, y: Self.pivot.y - 9)
                    .animation(motion.expressive, value: song.isPlaying)
                    .allowsHitTesting(false)
                // A speed dial and a pilot light, for the look.
                Circle()
                    .fill(song.isPlaying ? Color(red: 1, green: 0.55, blue: 0.3) : Color.white.opacity(0.18))
                    .frame(width: 5, height: 5)
                    .shadow(color: song.isPlaying ? Color(red: 1, green: 0.5, blue: 0.2).opacity(0.9) : .clear, radius: 3)
                    .offset(x: 176, y: 116)
                    .animation(motion.animation, value: song.isPlaying)
                Text("33")
                    .font(.system(size: 7.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.35))
                    .offset(x: 148, y: 113)
            }
            .frame(width: 190, height: 134, alignment: .topLeading)
        }
        .frame(height: 134)
        .environment(\.colorScheme, .dark)
    }

    /// Off to the side when paused; on the record when playing, moving in from 35° to 44° over the song.
    private var armAngle: Double {
        guard song.isPlaying else { return 4 }
        return 35 + 9 * song.progress(at: .now)
    }
}

private struct Record: View {
    let player: SpotifyPlayer
    let song: NowPlaying
    let diameter: CGFloat
    @Environment(\.wispMotion) private var motion

    var body: some View {
        ZStack {
            // The platter's rim, then the record and its grooves.
            Circle().fill(Color(white: 0.04)).frame(width: diameter + 4, height: diameter + 4)
            Circle().fill(Color(white: 0.07))
            ForEach(0..<7) { ring in
                Circle()
                    .strokeBorder(Color.white.opacity(ring.isMultiple(of: 3) ? 0.07 : 0.035), lineWidth: 0.6)
                    .padding(CGFloat(5 + ring * 6))
            }
            // Turned by Core Animation, so it costs Wisp's main thread nothing (see LayerMotion.swift).
            SpinningPicture(id: player.artwork.map { ObjectIdentifier($0) }, secondsPerTurn: 1.8,
                            isSpinning: song.isPlaying && motion.allowsAmbientMotion) { label }
                .frame(width: diameter * 0.42, height: diameter * 0.42)
            // Light catching the grooves stays put while the record turns under it.
            Circle()
                .fill(AngularGradient(colors: [.clear, .white.opacity(0.11), .clear, .clear, .white.opacity(0.07), .clear],
                                      center: .center, angle: .degrees(-30)))
                .allowsHitTesting(false)
            Circle().fill(Color(white: 0.75)).frame(width: 4.5, height: 4.5)
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
        .accessibilityHidden(true)
    }

    private var label: some View {
        ZStack {
            CoverArt(image: player.artwork, size: diameter * 0.42, cornerRadius: diameter)
            // A notch so the turning is visible even on a plain cover.
            Capsule().fill(.white.opacity(0.35)).frame(width: 1.5, height: 6).offset(y: -diameter * 0.15)
        }
        .clipShape(Circle())
    }
}

/// The arm: a pivot, a thin bar and a small head at the end. Drawn pointing down from its top center.
private struct Tonearm: View {
    let length: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.55)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 3, height: length)
                .offset(y: 6)
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(white: 0.78))
                .frame(width: 8, height: 15)
                .rotationEffect(.degrees(-18))
                .offset(x: -1.5, y: length - 2)
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.85), Color(white: 0.35)], center: .topLeading,
                                     startRadius: 1, endRadius: 14))
                .frame(width: 18, height: 18)
                .overlay(Circle().fill(Color(white: 0.2)).frame(width: 6, height: 6))
        }
        .frame(width: 24, height: length + 16, alignment: .top)
        .shadow(color: .black.opacity(0.5), radius: 2, x: -1, y: 2)
    }
}
