import AppKit
import AudioToolbox
import AVFAudio
import BrowserCore

/// Plays one voice's browser or keyboard sounds with as little delay as the Mac allows between a key going down and
/// its click coming out.
///
/// How: every sound for the voice is made up front (`ModSynth`, off the main thread) and kept as an audio buffer; an
/// `AVAudioEngine` stays running while Wisp is in front, with a few player nodes taking turns so fast typing can
/// overlap. A key press only hands a node a buffer that's already in memory, so the sound starts on the next audio
/// cycle (a few milliseconds, with the output's buffer asked down to 256 frames).
///
/// All the audio work happens in `ModSoundEngine`, on its own queue: the engine's calls can wait seconds on a
/// stalled output device, and on the main thread that froze typing. This class only hands sounds over.
///
/// Why not `NSSound` (what this used before): each `play()` sets up its own audio path, which adds tens of
/// milliseconds, more after a quiet spell, and the sound for a key was only made the first time it was pressed. The
/// engine costs a little while it runs, so it only runs while a sound mod is on and Wisp is in front
/// (`isActive`), and is gone when the mod is turned off. If the engine can't start (no output device), sounds fall
/// back to `NSSound`.
@MainActor
public final class ModSoundPlayer {
    public let voice: ModVoice
    /// 0–1.
    public var volume: Float {
        didSet { core.setVolume(volume) }
    }

    /// Wisp is in front: the engine runs. Set false when Wisp goes to the background, so nothing runs while you
    /// can't be typing into it.
    public var isActive = true {
        didSet {
            guard isActive != oldValue else { return }
            core.setActive(isActive)
        }
    }

    private let core: ModSoundEngine
    private var nextVariant = 0
    private var warmup: Task<Void, Never>?
    private var configurationObserver: NSObjectProtocol?
    /// Used only when the engine can't run.
    private var fallback: [String: NSSound] = [:]
    /// Rendering into memory instead of the speakers (tests).
    private let isOffline: Bool

    public convenience init(voice: ModVoice, volume: Float) {
        self.init(voice: voice, volume: volume, offline: false)
    }

    /// `offline`: render into memory with `render(frames:)` instead of playing (for tests; nothing is heard).
    init(voice: ModVoice, volume: Float, offline: Bool) {
        self.voice = voice
        self.volume = volume
        isOffline = offline
        core = ModSoundEngine(volume: volume, offline: offline)
        if !offline {
            let core = core
            configurationObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: core.observedEngine, queue: nil
            ) { _ in core.outputChanged() }
        }
        core.startSoon()
        warmUp()
    }

    public func play(_ event: ModSoundEvent) {
        let variant: Int
        if event == .key {
            nextVariant = (nextVariant + 1) % ModSynth.keyVariants
            variant = nextVariant
        } else {
            variant = 0
        }
        let voice = voice
        core.play(key: Self.key(event, variant),
                  samples: { ModSynth.effect(event, voice: voice, variant: variant) },
                  fallback: { [weak self] in self?.playFallback(event, variant: variant) })
    }

    /// Stops everything and lets the engine go. Call before dropping the player.
    public func stop() {
        warmup?.cancel()
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        core.stop()
        for sound in fallback.values where sound.isPlaying { sound.stop() }
    }

    // MARK: Buffers

    private nonisolated static func key(_ event: ModSoundEvent, _ variant: Int) -> String { "\(event.rawValue).\(variant)" }

    /// Every sound this voice can make, so no key press has to wait for one to be made.
    nonisolated static func sounds(for voice: ModVoice) -> [(event: ModSoundEvent, variant: Int, samples: [Float])] {
        ModSoundEvent.allCases.flatMap { event in
            (0..<(event == .key ? ModSynth.keyVariants : 1)).map { variant in
                (event, variant, ModSynth.effect(event, voice: voice, variant: variant))
            }
        }
    }

    private func warmUp() {
        let voice = voice, core = core
        warmup = Task {
            let sounds = await Task.detached(priority: .userInitiated) {
                Self.sounds(for: voice).map { (key: Self.key($0.event, $0.variant), samples: $0.samples) }
            }.value
            guard !Task.isCancelled else { return }
            await core.makeBuffers(sounds)
        }
    }

    /// Whether every sound is ready (tests).
    var isWarm: Bool { core.bufferCount == Self.sounds(for: voice).count }

    /// Waits until every sound is made (tests).
    func waitUntilWarm() async { await warmup?.value }

    // MARK: Fallback

    private func playFallback(_ event: ModSoundEvent, variant: Int) {
        guard !isOffline else { return }
        let key = Self.key(event, variant)
        if fallback[key] == nil {
            let data = ModSynth.wav(ModSynth.effect(event, voice: voice, variant: variant), sampleRate: ModSynth.effectRate)
            fallback[key] = NSSound(data: data)
        }
        guard let sound = fallback[key] else { return }
        sound.volume = volume
        if sound.isPlaying { sound.stop() }
        sound.play()
    }

    // MARK: Testing

    /// Renders `frames` of output into memory (offline players only), after any sounds already handed over.
    func render(frames: AVAudioFrameCount) -> [Float] { core.render(frames: frames) }
}
