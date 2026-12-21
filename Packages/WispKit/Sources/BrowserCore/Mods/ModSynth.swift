import Foundation

/// Makes every mod sound from math: short blips and clicks for browser and keyboard sounds, and seamless loops for
/// ambience, as 16-bit WAV data the app can play with `NSSound`.
///
/// Why synthesized: recorded sound packs would add megabytes to every download for something most people never
/// turn on. A click is a few milliseconds of decaying sine or noise; making one costs nothing and only happens when
/// its mod is on. Randomness is seeded, so the same mod always sounds the same (and tests can check it).
public enum ModSynth {
    /// Sample rate for browser and keyboard sounds.
    public static let effectRate = 44_100
    /// Sample rate for ambience loops (they're all low and soft, so half the rate loses nothing audible).
    public static let ambienceRate = 22_050
    /// How many slightly different takes each key sound has, so fast typing doesn't sound like a machine gun.
    public static let keyVariants = 4

    // MARK: Effects

    /// One sound for `event` in `voice`'s style, peaking at 0.7. `variant` (any number) nudges keys' pitch.
    public static func effect(_ event: ModSoundEvent, voice: ModVoice, variant: Int = 0) -> [Float] {
        var out: [Float]
        switch event {
        case .tabOpen: out = cue(voice, rising: true)
        case .tabClose: out = cue(voice, rising: false)
        case .spaceSwitch: out = chord(voice)
        case .key: out = key(voice, pitch: 1, variant: variant)
        case .keyReturn:
            out = voice == .typewriter ? typewriterBell() : key(voice, pitch: 0.75, variant: variant, longer: true)
        case .keyDelete: out = key(voice, pitch: 0.85, variant: variant)
        }
        fadeOut(&out, seconds: 0.004, rate: effectRate)
        normalize(&out, peak: 0.7)
        return out
    }

    /// Tab opened (rising) or closed (falling).
    private static func cue(_ voice: ModVoice, rising: Bool) -> [Float] {
        let low = 523.25, high = 783.99 // C5, G5
        let (from, to) = rising ? (low, high) : (high, low)
        switch voice {
        case .soft:
            return glide(from: from, to: to, seconds: 0.11, decay: 0.05, wave: .sine)
        case .retro:
            let steps = rising ? [440.0, 659.25, 880.0] : [880.0, 659.25, 440.0]
            return steps.flatMap { tone($0, seconds: 0.045, decay: 0.08, wave: .square) }
        case .glass:
            return bell(rising ? 1318.5 : 987.77, seconds: 0.5, decay: 0.16)
        case .typewriter:
            return mix(click(seed: rising ? 3 : 4, decay: 0.006), tone(rising ? 330 : 220, seconds: 0.06, decay: 0.02, wave: .sine), 0.5)
        case .bubbles:
            return glide(from: rising ? 380 : 760, to: rising ? 760 : 380, seconds: 0.09, decay: 0.04, wave: .sine)
        case .wood:
            let (first, second) = rising ? (587.33, 783.99) : (783.99, 587.33) // D5, G5
            return overlay(marimba(first, seconds: 0.3, decay: 0.06), marimba(second, seconds: 0.4, decay: 0.08), at: 0.07)
        case .pluck:
            let (first, second) = rising ? (329.63, 493.88) : (493.88, 329.63) // E4, B4
            return overlay(pluck(first, seconds: 0.4, seed: 60), pluck(second, seconds: 0.5, seed: 61), at: 0.08)
        case .scifi:
            return glide(from: rising ? 400 : 1600, to: rising ? 1600 : 400, seconds: 0.16, decay: 0.09, wave: .sine,
                         vibratoDepth: 0.05, vibratoRate: 28)
        case .mechanical:
            return overlay(click(seed: rising ? 70 : 71, decay: 0.0015), click(seed: 72, decay: 0.001), at: 0.05, level: 0.5)
        }
    }

    /// Space changed.
    private static func chord(_ voice: ModVoice) -> [Float] {
        switch voice {
        case .soft:
            return mix(tone(523.25, seconds: 0.22, decay: 0.09, wave: .sine), tone(659.25, seconds: 0.22, decay: 0.09, wave: .sine), 1)
        case .retro:
            return tone(523.25, seconds: 0.06, decay: 0.1, wave: .square) + tone(783.99, seconds: 0.09, decay: 0.1, wave: .square)
        case .glass:
            return mix(bell(1760, seconds: 0.6, decay: 0.2), bell(2217.46, seconds: 0.6, decay: 0.2), 0.7)
        case .typewriter:
            return click(seed: 5, decay: 0.008) + click(seed: 6, decay: 0.008)
        case .bubbles:
            return glide(from: 420, to: 840, seconds: 0.07, decay: 0.03, wave: .sine)
                + glide(from: 560, to: 1120, seconds: 0.07, decay: 0.03, wave: .sine)
        case .wood:
            return mix(marimba(523.25, seconds: 0.45, decay: 0.09), marimba(659.25, seconds: 0.45, decay: 0.09), 0.9) // C5 + E5
        case .pluck:
            // A strum: E, G♯, B, a few milliseconds apart, the way a pick crosses strings.
            let strings = [329.63, 415.30, 493.88]
            return strings.enumerated().reduce([Float]()) { sound, string in
                overlay(sound, pluck(string.element, seconds: 0.6, seed: 62 + UInt64(string.offset)),
                        at: Double(string.offset) * 0.025, level: 0.8)
            }
        case .scifi:
            let pew = glide(from: 1800, to: 500, seconds: 0.09, decay: 0.05, wave: .sine, vibratoDepth: 0.04, vibratoRate: 35)
            return overlay(pew, pew, at: 0.1, level: 0.8)
        case .mechanical:
            return (0..<3).reduce([Float]()) { sound, step in
                overlay(sound, click(seed: 73 + UInt64(step), decay: 0.0012), at: Double(step) * 0.04)
            }
        }
    }

    /// A key press. `pitch` scales the voice's base frequency (Return and Delete sit lower).
    private static func key(_ voice: ModVoice, pitch: Double, variant: Int, longer: Bool = false) -> [Float] {
        let v = ((variant % keyVariants) + keyVariants) % keyVariants
        let nudge = 1 + Double(v - keyVariants / 2) * 0.035
        let stretch = longer ? 1.6 : 1
        switch voice {
        case .soft:
            let body = glide(from: 150 * pitch * nudge, to: 95 * pitch * nudge, seconds: 0.07 * stretch,
                             decay: 0.022 * stretch, wave: .sine)
            return mix(body, click(seed: UInt64(10 + v), decay: 0.0015, highPass: false), 0.35)
        case .retro:
            return tone(1180 * pitch * nudge, seconds: 0.03 * stretch, decay: 0.03, wave: .square)
        case .glass:
            return bell(2093 * pitch * nudge, seconds: 0.18 * stretch, decay: 0.05 * stretch)
        case .typewriter:
            return mix(click(seed: UInt64(20 + v), decay: 0.005 * stretch),
                       tone(230 * pitch * nudge, seconds: 0.05, decay: 0.012, wave: .sine), 0.6)
        case .bubbles:
            let base = (380 + Double(v) * 95) * pitch
            return glide(from: base, to: base * 1.9, seconds: 0.06 * stretch, decay: 0.022 * stretch, wave: .sine)
        case .wood:
            return mix(marimba(700 * pitch * nudge, seconds: 0.12 * stretch, decay: 0.022 * stretch),
                       click(seed: UInt64(80 + v), decay: 0.0008, highPass: false), 0.15)
        case .pluck:
            // D, E, G, A: a pentatonic scale, so any run of keys sounds like a tune rather than a mistake.
            let scale = [293.66, 329.63, 392.0, 440.0]
            return pluck(scale[v] * pitch, seconds: 0.25 * stretch, seed: UInt64(90 + v), decay: 0.07 * stretch)
        case .scifi:
            return glide(from: 2400 * pitch * nudge, to: 900 * pitch * nudge, seconds: 0.05 * stretch, decay: 0.02 * stretch,
                         wave: .sine, vibratoDepth: 0.03, vibratoRate: 40)
        case .mechanical:
            // The switch clicks on the way down, the keycap bottoms out with a little body, then clicks again on release.
            let down = mix(click(seed: UInt64(100 + v), decay: 0.0012 * stretch),
                           tone(260 * pitch * nudge, seconds: 0.03 * stretch, decay: 0.006 * stretch, wave: .sine), 0.5)
            return overlay(down, click(seed: UInt64(110 + v), decay: 0.0009), at: 0.045, level: 0.45)
        }
    }

    /// The typewriter's end-of-line bell.
    private static func typewriterBell() -> [Float] {
        click(seed: 30, decay: 0.006) + bell(2400, seconds: 0.55, decay: 0.15)
    }

    // MARK: Building blocks

    enum Wave { case sine, square }

    /// A tone with a 3 ms attack and an exponential decay (`decay` is the time constant in seconds).
    static func tone(_ frequency: Double, seconds: Double, decay: Double, wave: Wave) -> [Float] {
        glide(from: frequency, to: frequency, seconds: seconds, decay: decay, wave: wave)
    }

    /// A tone that slides from one pitch to another (exponentially, as the ear hears pitch).
    /// `vibratoDepth` (a fraction of the pitch) and `vibratoRate` (Hz) add a warble.
    static func glide(from start: Double, to end: Double, seconds: Double, decay: Double, wave: Wave,
                      vibratoDepth: Double = 0, vibratoRate: Double = 0) -> [Float] {
        let rate = Double(effectRate)
        let count = max(Int(seconds * rate), 1)
        var out = [Float](repeating: 0, count: count)
        var phase = 0.0
        let attack = 0.003
        for i in 0..<count {
            let t = Double(i) / rate
            let frequency = start * pow(end / start, Double(i) / Double(count))
                * (1 + vibratoDepth * sin(2 * .pi * vibratoRate * t))
            phase += 2 * .pi * frequency / rate
            let value: Double = switch wave {
            case .sine: sin(phase)
            case .square: sin(phase) >= 0 ? 0.5 : -0.5 // half height: squares are loud
            }
            let envelope = min(t / attack, 1) * exp(-t / decay)
            out[i] = Float(value * envelope)
        }
        return out
    }

    /// A bell: the note plus the slightly out-of-tune overtones that make metal ring.
    static func bell(_ frequency: Double, seconds: Double, decay: Double) -> [Float] {
        let partials: [(ratio: Double, level: Double, decay: Double)] = [(1, 1, 1), (2.76, 0.4, 0.6), (5.4, 0.15, 0.35)]
        var out = [Float](repeating: 0, count: max(Int(seconds * Double(effectRate)), 1))
        for partial in partials {
            let part = tone(frequency * partial.ratio, seconds: seconds, decay: decay * partial.decay, wave: .sine)
            for i in out.indices { out[i] += part[i] * Float(partial.level) }
        }
        return out
    }

    /// A marimba note: wooden bars ring at the note plus two high, quickly fading overtones (about 4× and 10.7×).
    static func marimba(_ frequency: Double, seconds: Double, decay: Double) -> [Float] {
        let partials: [(ratio: Double, level: Double, decay: Double)] = [(1, 1, 1), (3.93, 0.3, 0.3), (10.7, 0.1, 0.12)]
        var out = [Float](repeating: 0, count: max(Int(seconds * Double(effectRate)), 1))
        for partial in partials where frequency * partial.ratio < Double(effectRate) / 2 {
            let part = tone(frequency * partial.ratio, seconds: seconds, decay: decay * partial.decay, wave: .sine)
            for i in out.indices { out[i] += part[i] * Float(partial.level) }
        }
        return out
    }

    /// A plucked string (Karplus–Strong): a burst of noise circulating through a delay line one period long, softened
    /// on every pass the way a real string loses its high notes first. `decay` fades it out on top.
    static func pluck(_ frequency: Double, seconds: Double, seed: UInt64, decay: Double = 0.25) -> [Float] {
        let rate = Double(effectRate)
        let count = max(Int(seconds * rate), 1)
        let period = max(Int((rate / frequency).rounded()), 2)
        var random = SeededRandom(seed: seed)
        var line = (0..<period).map { _ in random.nextSigned() }
        let mean = line.reduce(0, +) / Double(period)
        for j in line.indices { line[j] -= mean } // no DC: it would thump
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let j = i % period
            let value = line[j]
            line[j] = 0.5 * (value + line[(j + 1) % period]) * 0.998
            out[i] = Float(value * min(Double(i) / (0.002 * rate), 1) * exp(-Double(i) / rate / decay))
        }
        return out
    }

    /// `base` with `other` laid on top starting `seconds` in, scaled by `level`.
    static func overlay(_ base: [Float], _ other: [Float], at seconds: Double, level: Float = 1) -> [Float] {
        let offset = Int(seconds * Double(effectRate))
        var out = base + [Float](repeating: 0, count: max(0, offset + other.count - base.count))
        for i in other.indices { out[offset + i] += other[i] * level }
        return out
    }

    /// A burst of noise: a key's click. High-passed (each sample minus the last) for a sharper tick.
    static func click(seed: UInt64, decay: Double, highPass: Bool = true) -> [Float] {
        var random = SeededRandom(seed: seed)
        let rate = Double(effectRate)
        let count = Int(decay * 8 * rate)
        var out = [Float](repeating: 0, count: max(count, 1))
        var last = 0.0
        for i in out.indices {
            let white = random.nextSigned()
            let value = highPass ? white - last : white
            last = white
            out[i] = Float(value * exp(-Double(i) / rate / decay))
        }
        return out
    }

    /// `a` plus `b` scaled by `level`, as long as the longer of the two.
    static func mix(_ a: [Float], _ b: [Float], _ level: Float) -> [Float] {
        var out = [Float](repeating: 0, count: max(a.count, b.count))
        for i in a.indices { out[i] += a[i] }
        for i in b.indices { out[i] += b[i] * level }
        return out
    }

    static func fadeOut(_ samples: inout [Float], seconds: Double, rate: Int) {
        let count = min(Int(seconds * Double(rate)), samples.count)
        guard count > 0 else { return }
        for i in 0..<count { samples[samples.count - 1 - i] *= Float(i) / Float(count) }
    }

    static func normalize(_ samples: inout [Float], peak: Float) {
        let loudest = samples.lazy.map(abs).max() ?? 0
        guard loudest > 0 else { return }
        let scale = peak / loudest
        for i in samples.indices { samples[i] *= scale }
    }

    // MARK: Ambience

    /// A loop of `seconds` that repeats without a seam: the last second of a slightly longer take is blended into
    /// its start, so the end flows straight into the beginning.
    public static func ambience(_ kind: ModAmbience, seconds: Double = 12, seed: UInt64 = 7) -> [Float] {
        let rate = Double(ambienceRate)
        let length = Int(seconds * rate)
        let blend = Int(rate) // one second
        var random = SeededRandom(seed: seed)
        var raw = [Float](repeating: 0, count: length + blend)
        var brown = 0.0
        var pink = PinkNoise()
        // Short sounds dropped into the bed: rain drops, stream bubbles, fire pops and cricket chirps.
        var drops: [(start: Int, frequency: Double, level: Double)] = []
        var lastWhite = 0.0, wind = 0.0
        var nextChirp = [0.2 * rate, 0.65 * rate] // two crickets, out of step
        for i in raw.indices {
            let white = random.nextSigned()
            defer { lastWhite = white }
            brown = (brown + 0.02 * white) / 1.02
            let t = Double(i) / rate
            switch kind {
            case .brownNoise:
                raw[i] = Float(brown * 3.5)
            case .rain:
                var value = pink.next(white) * 0.5
                if random.nextUnit() < 9 / rate { // about nine drops a second
                    drops.append((i, 1800 + random.nextUnit() * 2800, 0.08 + random.nextUnit() * 0.22))
                }
                drops.removeAll { i - $0.start > Int(0.03 * rate) }
                for drop in drops {
                    let dt = Double(i - drop.start) / rate
                    value += sin(2 * .pi * drop.frequency * dt) * exp(-dt / 0.004) * drop.level
                }
                raw[i] = Float(value)
            case .waves:
                // Two swells per 12 s loop, so the swell lines up with the loop.
                let swell = pow(0.5 - 0.5 * cos(2 * .pi * t / (seconds / 2)), 1.5)
                let surf = brown * 3.5 + pink.next(white) * 0.12
                raw[i] = Float(surf * (0.2 + 0.8 * swell))
            case .fireplace:
                // A low rumble, quick crackles (high-passed noise a few ms long) and the odd louder pop.
                var value = brown * 2.2
                if random.nextUnit() < 7 / rate {
                    drops.append((i, 0.002 + random.nextUnit() * 0.004, 0.15 + random.nextUnit() * 0.35))
                }
                if random.nextUnit() < 0.6 / rate { drops.append((i, 0.012, 0.9)) }
                drops.removeAll { Double(i - $0.start) / rate > $0.frequency * 6 }
                for crackle in drops { // `frequency` holds the crackle's decay time here
                    let dt = Double(i - crackle.start) / rate
                    value += (white - lastWhite) * exp(-dt / crackle.frequency) * crackle.level
                }
                raw[i] = Float(value)
            case .wind:
                // Noise through a filter that opens as gusts rise; the gusts repeat twice and three times per loop.
                let gust = 0.5 + 0.3 * sin(2 * .pi * t / (seconds / 2)) + 0.2 * sin(2 * .pi * t / (seconds / 3) + 1)
                wind += (0.004 + 0.05 * gust * gust) * (white - wind)
                raw[i] = Float(wind * (0.4 + 0.6 * gust) + brown * 0.8)
            case .crickets:
                var value = pink.next(white) * 0.04
                for (cricket, frequency) in [4200.0, 4650.0].enumerated() where Double(i) >= nextChirp[cricket] {
                    drops.append((i, frequency, cricket == 0 ? 0.35 : 0.22))
                    nextChirp[cricket] += (cricket == 0 ? 0.85 : 1.25) * rate * (0.85 + random.nextUnit() * 0.3)
                }
                drops.removeAll { i - $0.start > Int(0.12 * rate) }
                for chirp in drops { // three 22 ms pulses, 45 ms apart
                    let dt = Double(i - chirp.start) / rate
                    let inPulse = dt.truncatingRemainder(dividingBy: 0.045)
                    guard inPulse < 0.022 else { continue }
                    value += sin(2 * .pi * chirp.frequency * dt) * sin(.pi * inPulse / 0.022) * chirp.level
                }
                raw[i] = Float(value)
            case .stream:
                // Running water: a pink bed, a bright hiss, and lots of tiny bubbles whose pitch rises as they pop.
                var value = pink.next(white) * 0.35 + (white - lastWhite) * 0.05
                if random.nextUnit() < 25 / rate {
                    drops.append((i, 600 + random.nextUnit() * 900, 0.05 + random.nextUnit() * 0.1))
                }
                drops.removeAll { i - $0.start > Int(0.05 * rate) }
                for bubble in drops {
                    let dt = Double(i - bubble.start) / rate
                    value += sin(2 * .pi * bubble.frequency * (dt + 6 * dt * dt)) * exp(-dt / 0.012) * bubble.level
                }
                raw[i] = Float(value)
            }
        }
        var out = Array(raw[0..<length])
        for i in 0..<min(blend, length) {
            let x = Double(i) / Double(blend) * .pi / 2
            out[i] = Float(Double(raw[i]) * sin(x) + Double(raw[length + i]) * cos(x))
        }
        normalize(&out, peak: 0.9)
        return out
    }

    // MARK: Pictures

    /// The loudest sample in each of `count` equal slices, 0–1: the bars of a waveform picture.
    public static func peaks(_ samples: [Float], count: Int) -> [Float] {
        guard count > 0, !samples.isEmpty else { return [] }
        return (0..<count).map { slice in
            let start = samples.count * slice / count
            let end = max(samples.count * (slice + 1) / count, start + 1)
            return min(samples[start..<min(end, samples.count)].lazy.map(abs).max() ?? 0, 1)
        }
    }

    /// What the store's waveform shows for a sound mod: its cues one after another, or two seconds of ambience.
    public static func sample(for mod: Mod) -> [Float] {
        let gap = [Float](repeating: 0, count: effectRate / 12)
        switch mod.effect {
        case .browserSounds(let voice):
            return [ModSoundEvent.tabOpen, .tabClose, .spaceSwitch].flatMap { effect($0, voice: voice) + gap }
        case .keyboardSounds(let voice):
            return (0..<6).flatMap { effect(.key, voice: voice, variant: $0) + gap } + effect(.keyReturn, voice: voice)
        case .ambience(let kind):
            return ambience(kind, seconds: 2)
        case .style, .filter, .spotifyTheme, .tool:
            return []
        }
    }

    // MARK: WAV

    /// 16-bit mono PCM WAV data for `samples` (clipped to −1…1).
    public static func wav(_ samples: [Float], sampleRate: Int) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func append(_ string: String) { data.append(contentsOf: Array(string.utf8)) }
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        append("RIFF"); append32(36 + bytes); append("WAVE")
        append("fmt "); append32(16); append16(1); append16(1)
        append32(UInt32(sampleRate)); append32(UInt32(sampleRate * 2)); append16(2); append16(16)
        append("data"); append32(bytes)
        for sample in samples {
            let clipped = min(max(sample, -1), 1)
            append16(UInt16(bitPattern: Int16(clipped * Float(Int16.max))))
        }
        return data
    }
}

/// A tiny seeded random source (SplitMix64), so synthesized sounds are the same every time.
struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0..<1.
    mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    /// −1..<1.
    mutating func nextSigned() -> Double { nextUnit() * 2 - 1 }
}

/// Pink noise from white (Paul Kellet's economy filter): softer and more natural than white, like rain on a roof.
struct PinkNoise {
    private var b0 = 0.0, b1 = 0.0, b2 = 0.0

    mutating func next(_ white: Double) -> Double {
        b0 = 0.99765 * b0 + white * 0.0990460
        b1 = 0.96300 * b1 + white * 0.2965164
        b2 = 0.57000 * b2 + white * 1.0526913
        return (b0 + b1 + b2 + white * 0.1848) * 0.25
    }
}
