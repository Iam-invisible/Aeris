import Testing
@testable import BrowserCore

@Suite("Tab volume")
struct TabVolumeLevelTests {
    @Test func clampsAndRounds() {
        #expect(TabVolumeLevel.clamped(1.4) == 1)
        #expect(TabVolumeLevel.clamped(-0.2) == 0)
        #expect(TabVolumeLevel.clamped(0.456) == 0.46)
        #expect(TabVolumeLevel.clamped(.nan) == 1)
    }

    @Test func percents() {
        #expect(TabVolumeLevel.percent(0.5) == "50%")
        #expect(TabVolumeLevel.percent(1) == "100%")
        #expect(TabVolumeLevel.percent(0.004) == "0%")
    }

    @Test func speakerGlyph() {
        #expect(TabVolumeLevel.systemImage(volume: 1, muted: false) == "speaker.wave.2.fill")
        #expect(TabVolumeLevel.systemImage(volume: 0.5, muted: false) == "speaker.wave.1.fill")
        #expect(TabVolumeLevel.systemImage(volume: 0.2, muted: false) == "speaker.fill")
        #expect(TabVolumeLevel.systemImage(volume: 0, muted: false) == "speaker.slash.fill")
        #expect(TabVolumeLevel.systemImage(volume: 1, muted: true) == "speaker.slash.fill")
    }

    @Test func mixerListsPlayingMutedOrTurnedDownTabs() {
        #expect(TabVolumeLevel.belongsInMixer(isAudible: true, isMuted: false, volume: 1))
        #expect(TabVolumeLevel.belongsInMixer(isAudible: false, isMuted: true, volume: 1))
        #expect(TabVolumeLevel.belongsInMixer(isAudible: false, isMuted: false, volume: 0.5))
        #expect(!TabVolumeLevel.belongsInMixer(isAudible: false, isMuted: false, volume: 1))
    }

    @MainActor @Test func turnedDown() {
        let tab = BrowserTab()
        #expect(!tab.isTurnedDown)
        tab.volume = 0.5
        #expect(tab.isTurnedDown)
        tab.isMuted = true
        #expect(!tab.isTurnedDown)
    }
}
