import BrowserCore
import Foundation
import Testing

@Suite struct Loudness {
    /// RMS of what's left after a one-pole high-pass at `cutoff` Hz: roughly what laptop speakers can play.
    func highRMS(_ s: [Float], cutoff: Double) -> Double {
        let rc = 1 / (2 * .pi * cutoff), dt = 1 / Double(ModSynth.effectRate), a = rc / (rc + dt)
        var y = 0.0, last = 0.0, sum = 0.0
        for x in s.map(Double.init) { y = a * (y + x - last); last = x; sum += y * y }
        // Over the first 30 ms, which is what the ear judges a click by.
        return sqrt(sum / Double(max(min(s.count, ModSynth.effectRate * 30 / 1000), 1)))
    }

    @Test func keys() {
        for voice in ModVoice.allCases {
            let key = ModSynth.effect(.key, voice: voice)
            print("LOUD", voice, String(format: "full %.3f  >300Hz %.3f  ms %d", highRMS(key, cutoff: 1), highRMS(key, cutoff: 300),
                                        key.count * 1000 / ModSynth.effectRate))
        }
    }
}
