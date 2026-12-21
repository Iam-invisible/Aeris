import Foundation

/// The small rules behind each tab's own volume: the range, the presets in the speaker's menu, the speaker's
/// glyph and its wording, and which tabs the sound mixer lists.
///
/// Why: the volume lives on `BrowserTab` and is applied by a page script (MediaControls' `TabVolume`); these
/// choices are plain values, so they're unit-tested here.
public enum TabVolumeLevel {
    /// The levels the speaker's right-click menu offers.
    public static let presets: [Double] = [1, 0.75, 0.5, 0.25]

    /// Into 0…1, rounded to whole percents so a slider's tiny moves don't each reach the page.
    public static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return (min(max(value, 0), 1) * 100).rounded() / 100
    }

    /// "50%".
    public static func percent(_ value: Double) -> String {
        "\(Int((clamped(value) * 100).rounded()))%"
    }

    /// The speaker for a tab: crossed out when muted or at zero, fewer waves when turned down.
    public static func systemImage(volume: Double, muted: Bool) -> String {
        if muted || volume <= 0 { return "speaker.slash.fill" }
        if volume < 0.34 { return "speaker.fill" }
        if volume < 1 { return "speaker.wave.1.fill" }
        return "speaker.wave.2.fill"
    }

    /// Whether the sound mixer lists a tab: it's playing, muted, or turned down.
    public static func belongsInMixer(isAudible: Bool, isMuted: Bool, volume: Double) -> Bool {
        isAudible || isMuted || volume < 1
    }
}

public extension BrowserTab {
    /// True while this tab plays at less than the page's own level (but isn't muted).
    var isTurnedDown: Bool { !isMuted && volume < 1 }
}
