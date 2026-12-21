import AppKit
import BrowserCore
import Mods
import WebEngine
import WebKit

/// Keeps pages, sounds and the ambience loop in step with the mods that are on. AppController makes it only while
/// the Mods feature is on and at least one mod is picked, and drops it after turning everything off, so mods cost
/// nothing until one is chosen.
///
/// Why one object for all five kinds: they share one settings value and one moment to apply it, and the window code
/// only needs a single place to send "a tab opened".
@MainActor
final class ModsController {
    /// The controller while one exists, for `ModsController.play(_:)`.
    private static weak var active: ModsController?

    /// Every page open right now, to restyle without a reload.
    private let openWebViews: () -> [WKWebView]
    private var sheets: [String: String] = [:]
    private var browserSounds: ModSoundPlayer?
    private var keySounds: ModSoundPlayer?
    private var ambience: AmbiencePlayer?
    private var keyMonitor: Any?
    private var activationObservers: [NSObjectProtocol] = []

    init(openWebViews: @escaping () -> [WKWebView]) {
        self.openWebViews = openWebViews
        Self.active = self
    }

    /// A tab opened or closed, or the Space changed: plays the browser sound mod's sound, if one is on.
    static func play(_ event: ModSoundEvent) {
        active?.browserSounds?.play(event)
    }

    /// Applies `settings`. With `featureOn` false, everything is turned off.
    func apply(_ settings: ModSettings, featureOn: Bool) {
        let newSheets = featureOn ? ModStylesheets.sheets(for: settings.pageMods) : [:]
        if newSheets != sheets {
            sheets = newSheets
            WebProfile.setFeatureScript(ModScript.userScript(sheets: newSheets), named: ModScript.scriptName)
            for webView in openWebViews() {
                Task { await ModScript.update(webView, sheets: newSheets) }
            }
        }

        let soundVolume = Float(settings.soundVolume)
        let browserVoice = featureOn ? settings.active(.browserSounds).flatMap(Self.voice(of:)) : nil
        if browserVoice != browserSounds?.voice {
            browserSounds?.stop()
            browserSounds = browserVoice.map { ModSoundPlayer(voice: $0, volume: soundVolume) }
        }
        browserSounds?.volume = soundVolume

        let keyVoice = featureOn ? settings.active(.keyboardSounds).flatMap(Self.voice(of:)) : nil
        if keyVoice != keySounds?.voice {
            keySounds?.stop()
            keySounds = keyVoice.map { ModSoundPlayer(voice: $0, volume: soundVolume) }
        }
        keySounds?.volume = soundVolume
        keySounds == nil ? removeKeyMonitor() : installKeyMonitor()

        let ambienceKind: ModAmbience? = if featureOn, case .ambience(let kind)? = settings.active(.ambience)?.effect {
            kind
        } else {
            nil
        }
        if ambienceKind != ambience?.kind {
            ambience?.stop()
            ambience = ambienceKind.map { AmbiencePlayer(kind: $0, volume: Float(settings.ambienceVolume)) }
        }
        ambience?.volume = Float(settings.ambienceVolume)
        ambience == nil && browserSounds == nil && keySounds == nil ? stopFollowingActivation() : followActivation()
    }

    private static func voice(of mod: Mod) -> ModVoice? {
        switch mod.effect {
        case .browserSounds(let voice), .keyboardSounds(let voice): voice
        default: nil
        }
    }

    // MARK: Keyboard sounds

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isRepeat = event.isARepeat
            let keyCode = event.keyCode
            MainActor.assumeIsolated {
                // Shortcuts (⌘, ⌃) and held keys stay quiet; typing, Return and Delete click.
                guard !isRepeat, flags.isDisjoint(with: [.command, .control]) else { return }
                self?.keySounds?.play(Self.keyEvent(for: keyCode))
            }
            return event
        }
    }

    private static func keyEvent(for keyCode: UInt16) -> ModSoundEvent {
        switch keyCode {
        case 36, 76: .keyReturn // Return, keypad Enter
        case 51, 117: .keyDelete // Delete, forward delete
        default: .key
        }
    }

    private func removeKeyMonitor() {
        guard let keyMonitor else { return }
        NSEvent.removeMonitor(keyMonitor)
        self.keyMonitor = nil
    }

    // MARK: Sounds follow Wisp being in front

    /// Ambience is heard and the sound players' audio engines run only while Wisp is in front.
    private func followActivation() {
        setInFront(NSApp.isActive)
        guard activationObservers.isEmpty else { return }
        let center = NotificationCenter.default
        for (name, inFront) in [(NSApplication.didBecomeActiveNotification, true),
                                (NSApplication.didResignActiveNotification, false)] {
            activationObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setInFront(inFront) }
            })
        }
    }

    private func setInFront(_ inFront: Bool) {
        ambience?.isAudible = inFront
        browserSounds?.isActive = inFront
        keySounds?.isActive = inFront
    }

    private func stopFollowingActivation() {
        activationObservers.forEach(NotificationCenter.default.removeObserver)
        activationObservers = []
    }
}
