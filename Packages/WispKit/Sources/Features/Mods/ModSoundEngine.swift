import AudioToolbox
import AVFAudio
import BrowserCore
import Foundation
import os

/// The audio side of `ModSoundPlayer`: the `AVAudioEngine`, its player nodes and the ready-made buffers, all used
/// only on one serial queue.
///
/// Why a queue of its own: `AVAudioPlayerNode.play()` waits for the output device's next I/O cycle, and starting the
/// engine talks to the audio server. When the device stalls (Bluetooth headphones waking, the output switching,
/// the Mac waking from sleep) those calls wait for seconds. They used to run on the main thread for every key
/// press, which froze the whole browser while typing (DECISIONS.md "Mod sounds never touch the audio engine on the
/// main thread"). Now a key press only queues work here, and while the queue is stuck, further sounds are dropped.
final class ModSoundEngine: @unchecked Sendable {
    // @unchecked Sendable: every stored var below (and the engine and nodes) is read and written only on `queue`,
    // a serial queue; `init` sets them up before the object is shared. `waiting` is guarded by its own lock.
    private let queue = DispatchQueue(label: "wisp.mod-sounds", qos: .userInteractive)
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var isActive = true
    private let isOffline: Bool
    /// Sounds handed to the queue and not yet started. Past `maxWaiting` the queue is stuck, so new ones are dropped.
    private let waiting = OSAllocatedUnfairLock(initialState: 0)
    private static let maxWaiting = 2

    /// How many sounds can overlap (each node cuts its own last sound, so this is the overlap depth).
    private static let voices = 4
    /// The output's buffer, in frames: 256 at 44.1 kHz is about 6 ms.
    private static let ioFrames: UInt32 = 256

    init(volume: Float, offline: Bool) {
        isOffline = offline
        format = AVAudioFormat(standardFormatWithSampleRate: Double(ModSynth.effectRate), channels: 1)!
        for _ in 0..<Self.voices {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.mainMixerNode.outputVolume = volume
        if offline {
            try? engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
        } else {
            Self.askForSmallOutputBuffer(engine)
        }
    }

    /// The engine whose configuration changes to watch for.
    var observedEngine: AVAudioEngine { engine }

    // MARK: Called from the main thread (never waits)

    /// Plays `samples` (kept as buffer `key`). `fallback` runs on the main thread if the engine can't run.
    func play(key: String, samples: @escaping @Sendable () -> [Float], fallback: @escaping @MainActor @Sendable () -> Void) {
        let accepted = waiting.withLock { count -> Bool in
            guard count < Self.maxWaiting else { return false }
            count += 1
            return true
        }
        guard accepted else { return }
        queue.async { [self] in
            defer { waiting.withLock { $0 -= 1 } }
            if !engine.isRunning, isActive { start() }
            guard engine.isRunning else {
                DispatchQueue.main.async { MainActor.assumeIsolated { fallback() } }
                return
            }
            guard let buffer = buffers[key] ?? makeBuffer(samples(), key: key) else { return }
            let player = players[nextPlayer]
            nextPlayer = (nextPlayer + 1) % players.count
            // Stop, schedule, play: this cuts the node's last sound and restarts its clock, so the new one begins on
            // the next audio cycle. Scheduling onto a node that has been idle while "playing" puts the sound at the
            // start of its timeline, which is already past, and it's never heard.
            player.stop()
            player.scheduleBuffer(buffer)
            player.play()
        }
    }

    func setVolume(_ volume: Float) {
        queue.async { [self] in engine.mainMixerNode.outputVolume = volume }
    }

    func setActive(_ active: Bool) {
        queue.async { [self] in
            isActive = active
            if active { start() } else if engine.isRunning { engine.pause() }
        }
    }

    /// The output changed (headphones, a display's speakers): the engine stopped; start it again.
    func outputChanged() {
        queue.async { [self] in if isActive { start() } }
    }

    /// Starts the engine soon (at creation).
    func startSoon() {
        queue.async { [self] in start() }
    }

    func stop() {
        queue.async { [self] in
            for player in players { player.stop() }
            engine.stop()
        }
    }

    /// Turns `sounds` into buffers on the queue, then returns.
    func makeBuffers(_ sounds: [(key: String, samples: [Float])]) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async { [self] in
                for sound in sounds where buffers[sound.key] == nil { makeBuffer(sound.samples, key: sound.key) }
                done.resume()
            }
        }
    }

    var bufferCount: Int { queue.sync { buffers.count } }

    /// Renders `frames` of output into memory (offline engines only, for tests). Runs after any queued sounds.
    func render(frames: AVAudioFrameCount) -> [Float] {
        queue.sync {
            guard isOffline, let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: frames),
                  (try? engine.renderOffline(frames, to: buffer)) == .success,
                  let channel = buffer.floatChannelData?[0] else { return [] }
            return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
    }

    // MARK: On the queue

    private func start() {
        guard !engine.isRunning else { return }
        engine.prepare()
        try? engine.start()
    }

    @discardableResult
    private func makeBuffer(_ samples: [Float], key: String) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        buffers[key] = buffer
        return buffer
    }

    /// Asks the output device for a small buffer, so a scheduled sound reaches the speakers sooner. The device may
    /// pick a larger one (other apps share it), which only means a little more delay.
    private static func askForSmallOutputBuffer(_ engine: AVAudioEngine) {
        guard let unit = engine.outputNode.audioUnit else { return }
        var frames = ioFrames
        AudioUnitSetProperty(unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0,
                             &frames, UInt32(MemoryLayout<UInt32>.size))
    }
}
