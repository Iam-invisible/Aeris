import AppKit
import BrowserCore

/// Loops one ambience (rain, brown noise, waves). The loop is synthesized off the main thread when the mod is turned
/// on (about half a megabyte of WAV for 12 seconds), then played by a looping `NSSound`.
///
/// Why `isAudible` and not just play/stop: Wisp pauses the loop while another app is in front and resumes it when
/// you come back, without making the sound again.
@MainActor
public final class AmbiencePlayer {
    public let kind: ModAmbience
    /// 0–1.
    public var volume: Float {
        didSet { sound?.volume = volume }
    }
    /// Whether it should be playing right now (Wisp in front). Set it as often as you like.
    public var isAudible = false {
        didSet { if isAudible != oldValue { applyAudible() } }
    }

    private var sound: NSSound?
    private var making: Task<Void, Never>?

    public init(kind: ModAmbience, volume: Float) {
        self.kind = kind
        self.volume = volume
        let kind = kind
        making = Task { [weak self] in
            let data = await Task.detached(priority: .utility) {
                ModSynth.wav(ModSynth.ambience(kind), sampleRate: ModSynth.ambienceRate)
            }.value
            guard let self, !Task.isCancelled, let sound = NSSound(data: data) else { return }
            sound.loops = true
            sound.volume = self.volume
            self.sound = sound
            self.applyAudible()
        }
    }

    private func applyAudible() {
        guard let sound else { return }
        if isAudible {
            if !sound.resume() { sound.play() }
        } else if sound.isPlaying {
            sound.pause()
        }
    }

    /// Stops for good (the mod was turned off).
    public func stop() {
        making?.cancel()
        sound?.stop()
        sound = nil
    }
}
