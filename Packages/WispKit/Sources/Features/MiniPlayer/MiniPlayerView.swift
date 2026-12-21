import BrowserCore
import DesignSystem
import SwiftUI

/// The Spotify mini player in the look you picked, with a small button (on hover) and a right-click menu to
/// change it. Shown in the sidebar, or in a popover from the compact tab bar.
///
/// Why built in: checking or skipping a song is a frequent, tiny job that shouldn't need a trip to another
/// app. It reads Spotify's own broadcast and controls it with Apple Events; nothing runs while it's off.
public struct MiniPlayerView: View {
    let player: SpotifyPlayer
    let style: MiniPlayerStyle
    let setStyle: (MiniPlayerStyle) -> Void
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    public init(player: SpotifyPlayer, style: MiniPlayerStyle, setStyle: @escaping (MiniPlayerStyle) -> Void) {
        self.player = player
        self.style = style
        self.setStyle = setStyle
    }

    public var body: some View {
        VStack(spacing: 6) {
            if let song = player.nowPlaying {
                Group {
                    switch style {
                    case .mini: SimplePlayerView(player: player, song: song)
                    case .vinyl: VinylPlayerView(player: player, song: song)
                    case .aura: AuraPlayerView(player: player, song: song)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .overlay(alignment: .topTrailing) {
                    if hovering { styleButton.transition(.opacity) }
                }
                .wispContextMenu { menu }
            }
            if player.showsAccessHint { AccessHint(player: player) }
        }
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Spotify")
    }

    private var styleButton: some View {
        Button { change(to: style.next) } label: {
            Image(systemName: style.next.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(.regularMaterial))
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(.secondary)
        .offset(x: 6, y: -6)
        .wispHelp("Switch to \(style.next.displayName)")
    }

    @ViewBuilder private var menu: some View {
        ForEach(MiniPlayerStyle.allCases, id: \.self) { option in
            Button { change(to: option) } label: {
                Label(option.displayName, systemImage: option == style ? "checkmark" : option.systemImage)
            }
        }
        WispMenuDivider()
        Button(player.openHelp) { player.openSpotify() }
    }

    private func change(to option: MiniPlayerStyle) {
        withMotion(motion) { setStyle(option) }
    }
}

/// macOS said no to controlling Spotify; says where to allow it.
private struct AccessHint: View {
    let player: SpotifyPlayer

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("To play and skip from here, allow \(Brand.name) to control Spotify.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Open") { player.openAutomationSettings() }
                .buttonStyle(.wispLink)
                .font(.system(size: 10.5, weight: .medium))
        }
        .padding(.horizontal, 4)
    }
}
