import AppKit
import Testing
@testable import BrowserCore
@testable import Mods

/// The synthesized WAVs open as `NSSound`s with the right length. Nothing is played.
@MainActor
@Suite("Mod sounds")
struct ModSoundTests {
    @Test func effectsDecodeAsSounds() throws {
        for voice in ModVoice.allCases {
            let samples = ModSynth.effect(.keyReturn, voice: voice)
            let sound = try #require(NSSound(data: ModSynth.wav(samples, sampleRate: ModSynth.effectRate)))
            #expect(abs(sound.duration - Double(samples.count) / Double(ModSynth.effectRate)) < 0.01)
        }
    }

    @Test func everySoundIsReadyBeforeTheFirstKey() async {
        for voice in ModVoice.allCases {
            let player = ModSoundPlayer(voice: voice, volume: 0, offline: true)
            await player.waitUntilWarm()
            #expect(player.isWarm, "\(voice)")
            player.stop()
        }
    }

    /// A key press is heard on the very next audio cycle: rendering into memory right after `play`, the click is
    /// there within the first millisecond, not after a gap.
    @Test func aKeyStartsOnTheNextAudioCycle() async throws {
        for voice in ModVoice.allCases {
            let player = ModSoundPlayer(voice: voice, volume: 1, offline: true)
            await player.waitUntilWarm()
            _ = player.render(frames: 2048) // the engine has been running with nothing to play, as before most keys
            player.play(.key)
            let out = player.render(frames: 512)
            let first = try #require(out.firstIndex { abs($0) > 0.01 }, "\(voice) made no sound")
            #expect(first < ModSynth.effectRate / 1000, "\(voice) starts \(first) samples late")
            player.stop()
        }
    }

    @Test func fastTypingOverlapsInsteadOfQueueing() async throws {
        let player = ModSoundPlayer(voice: .typewriter, volume: 1, offline: true)
        await player.waitUntilWarm()
        player.play(.key)
        _ = player.render(frames: 64)
        player.play(.key) // 1.5 ms later, while the first is still ringing
        let out = player.render(frames: 64)
        #expect(out.prefix(32).contains { abs($0) > 0.01 })
        player.stop()
    }

    @Test func ambienceDecodesAsALoop() throws {
        let samples = ModSynth.ambience(.waves, seconds: 2)
        let sound = try #require(NSSound(data: ModSynth.wav(samples, sampleRate: ModSynth.ambienceRate)))
        #expect(abs(sound.duration - 2) < 0.01)
    }
}
