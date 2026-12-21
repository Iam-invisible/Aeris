import BrowserCore
import DesignSystem
import MiniPlayer
import SwiftUI

/// The mini player in compact layouts: a note in the tab bar (a waveform while a song plays) that opens the
/// player in a popover. Only there while Spotify is open with the feature on.
struct MiniPlayerButton: View {
    let model: BrowserWindowModel
    @State private var showing = false

    var body: some View {
        if let player = model.miniPlayer, player.isShown {
            IconButton(player.nowPlaying?.isPlaying == true ? "waveform" : "music.note", help: playingHelp(player)) {
                showing.toggle()
            }
            .wispPopover(isPresented: $showing) {
                MiniPlayerView(player: player, style: model.settings.settings.miniPlayerStyle) { style in
                    model.settings.update { $0.miniPlayerStyle = style }
                }
                .frame(width: 252)
                .padding(12)
            }
        }
    }

    private func playingHelp(_ player: SpotifyPlayer) -> String {
        guard let song = player.nowPlaying, !song.title.isEmpty else { return "Spotify" }
        return song.artist.isEmpty ? song.title : "\(song.title) — \(song.artist)"
    }
}
