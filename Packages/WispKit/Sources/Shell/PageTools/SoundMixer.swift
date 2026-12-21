import BrowserCore
import DesignSystem
import MediaControls
import SwiftUI

/// A speaker in the sidebar's bottom row (and the compact tab bar) while any tab plays sound, is muted or
/// is turned down. It opens the sound mixer: one slider per tab.
struct SoundMixerButton: View {
    let model: BrowserWindowModel

    var body: some View {
        let tabs = model.soundMixerTabs
        if !tabs.isEmpty || model.showsSoundMixer {
            IconButton(tabs.contains { $0.isAudible && !$0.isMuted } ? "speaker.wave.2" : "speaker", help: "Sound mixer") {
                model.showsSoundMixer.toggle()
            }
            .wispPopover(isPresented: Binding(get: { model.showsSoundMixer }, set: { model.showsSoundMixer = $0 }),
                         placement: model.settings.settings.layout.isSidebar ? .above : .below) {
                SoundMixerPanel(model: model)
            }
            .transition(.opacity.combined(with: .scale(scale: 0.8)))
        }
    }
}

/// Every tab that's playing (or muted, or turned down), each with its own volume, like the Mac's own sound
/// mixer but per tab. Click a tab's name to go to it.
///
/// Why: a video call in one tab and music in another want different levels, and the only tool so far was
/// all-or-nothing mute.
struct SoundMixerPanel: View {
    let model: BrowserWindowModel

    var body: some View {
        let tabs = model.soundMixerTabs
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sound").font(.system(size: 13, weight: .semibold))
                Spacer()
                if tabs.contains(where: { $0.volume < 1 }) {
                    Button("Reset") { for tab in tabs { model.setVolume(1, for: tab) } }
                        .buttonStyle(.wispText)
                        .font(.system(size: 11))
                        .wispHelp("Put every tab back at full volume")
                }
            }
            if tabs.isEmpty {
                Text("Nothing is playing right now. Tabs that play sound show here, each with its own volume.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(tabs) { SoundMixerRow(model: model, tab: $0) }
            }
        }
        .padding(14)
        .frame(width: 290)
    }
}

private struct SoundMixerRow: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                model.showsSoundMixer = false
                model.select(tab.id)
            } label: {
                HStack(spacing: 7) {
                    FaviconView(image: tab.favicon, size: 14)
                    Text(tab.title.isEmpty ? (tab.url?.host() ?? "Tab") : tab.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                    if tab.isAudible, !tab.isMuted {
                        Image(systemName: "waveform")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: model.motion.allowsAmbientMotion)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .wispHelp("Go to this tab")
            HStack(spacing: 8) {
                if TabAudio.isSupported {
                    Button { model.toggleMute(tab) } label: {
                        Image(systemName: TabVolumeLevel.systemImage(volume: tab.volume, muted: tab.isMuted))
                            .font(.system(size: 11, weight: .medium))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 18)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .wispHelp(tab.isMuted ? "Unmute" : "Mute")
                    .accessibilityLabel(tab.isMuted ? "Unmute \(tab.title)" : "Mute \(tab.title)")
                }
                WispSlider("Volume for \(tab.title)", value: Binding(get: { tab.isMuted ? 0 : tab.volume },
                                                                     set: { model.setVolume($0, for: tab) }))
                Text(tab.isMuted ? "Muted" : TabVolumeLevel.percent(tab.volume))
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }
}

/// The speaker's right-click menu: mute, a few levels, and the mixer.
struct TabVolumeMenu: View {
    let model: BrowserWindowModel
    let tab: BrowserTab

    var body: some View {
        if TabAudio.isSupported {
            Button(tab.isMuted ? "Unmute Tab" : "Mute Tab") { model.toggleMute(tab) }
            WispMenuDivider()
        }
        ForEach(TabVolumeLevel.presets, id: \.self) { level in
            Toggle(TabVolumeLevel.percent(level), isOn: Binding(
                get: { !tab.isMuted && tab.volume == level },
                set: { _ in model.setVolume(level, for: tab) }))
        }
        WispMenuDivider()
        Button("Sound Mixer…") { model.showsSoundMixer = true }
    }
}
