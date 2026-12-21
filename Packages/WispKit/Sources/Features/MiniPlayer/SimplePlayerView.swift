import BrowserCore
import DesignSystem
import SwiftUI

/// The simple look: cover, song and controls in one row, with a thin progress line under it.
struct SimplePlayerView: View {
    let player: SpotifyPlayer
    let song: NowPlaying
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 9) {
                Button { player.openSpotify() } label: {
                    CoverArt(image: player.artwork, size: 36, cornerRadius: 6)
                }
                .buttonStyle(PressableStyle())
                .wispHelp(player.openHelp)
                SongTitle(song: song)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SpotifyButton(player: player, size: 14)
                    .padding(.horizontal, -4)
                TransportRow(player: player, withSwitches: false, playDiameter: 26, playFill: .clear, playGlyph: .primary)
            }
            PlaybackScrubber(player: player)
                .padding(.horizontal, 2)
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 2)
        .background {
            // In a Sage window the player sits on a Sage panel, like the design's now-playing card.
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            if sage {
                shape.fill(WispSage.panel(scheme)).overlay(shape.strokeBorder(WispSage.edge(scheme)))
            } else {
                shape.fill(Color.primary.opacity(0.045))
            }
        }
    }
}
