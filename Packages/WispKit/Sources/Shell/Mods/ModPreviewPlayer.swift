import BrowserCore
import Mods
import Observation

/// "Listen" in the Mods store: plays a short sample of a sound mod without installing it. Browser sounds play their
/// three cues, keyboard sounds a burst of typing and Return, ambience five seconds of its loop. Made by the store
/// page and stopped when it closes. A product page's "try it" field plays keys through it too (`type`).
@MainActor
@Observable
final class ModPreviewPlayer {
    /// The mod being played, for the Listen button's state.
    private(set) var playingID: String?
    /// The keyboard mod being tried out by typing.
    @ObservationIgnored private var typingID: String?
    @ObservationIgnored private var sounds: ModSoundPlayer?
    @ObservationIgnored private var ambience: AmbiencePlayer?
    @ObservationIgnored private var task: Task<Void, Never>?

    func toggle(_ mod: Mod, settings: ModSettings) {
        if playingID == mod.id { stop() } else { play(mod, settings: settings) }
    }

    func play(_ mod: Mod, settings: ModSettings) {
        stop()
        let steps: [(ModSoundEvent, Double)]
        switch mod.effect {
        case .browserSounds(let voice):
            sounds = ModSoundPlayer(voice: voice, volume: Float(max(settings.soundVolume, 0.3)))
            steps = [(.tabOpen, 0), (.tabClose, 0.5), (.spaceSwitch, 0.5)]
        case .keyboardSounds(let voice):
            sounds = ModSoundPlayer(voice: voice, volume: Float(max(settings.soundVolume, 0.3)))
            let gaps = [0, 0.13, 0.11, 0.16, 0.12, 0.2, 0.11, 0.14, 0.12, 0.3]
            steps = gaps.map { (.key, $0) } + [(.keyDelete, 0.25), (.keyReturn, 0.3)]
        case .ambience(let kind):
            let player = AmbiencePlayer(kind: kind, volume: Float(max(settings.ambienceVolume, 0.3)))
            player.isAudible = true
            ambience = player
            steps = []
        case .style, .filter, .spotifyTheme, .tool:
            return
        }
        playingID = mod.id
        task = Task { [weak self] in
            for (event, gap) in steps {
                try? await Task.sleep(for: .seconds(gap))
                guard !Task.isCancelled else { return }
                self?.sounds?.play(event)
            }
            try? await Task.sleep(for: .seconds(steps.isEmpty ? 5 : 0.8))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    /// One key typed into a keyboard mod's try-it field. The voice stays ready until something else plays or the
    /// page closes.
    func type(_ event: ModSoundEvent, with mod: Mod, settings: ModSettings) {
        guard case .keyboardSounds(let voice) = mod.effect else { return }
        if typingID != mod.id {
            stop()
            sounds = ModSoundPlayer(voice: voice, volume: Float(max(settings.soundVolume, 0.3)))
            typingID = mod.id
        }
        sounds?.play(event)
    }

    func stop() {
        typingID = nil
        task?.cancel()
        task = nil
        sounds?.stop()
        sounds = nil
        ambience?.stop()
        ambience = nil
        playingID = nil
    }
}
