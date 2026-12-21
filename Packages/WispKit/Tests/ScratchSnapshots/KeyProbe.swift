import AppKit
import BrowserCore
import Mods
import Testing
@testable import Shell

@MainActor @Suite struct KeyProbe {
    private func pools(_ controller: ModsController) -> [NSSound] {
        guard let player = Mirror(reflecting: controller).children.first(where: { $0.label == "keySounds" })?.value as? ModSoundPlayer
        else { return [] }
        let pools = Mirror(reflecting: player).children.first { $0.label == "pools" }?.value as? [String: [NSSound]] ?? [:]
        return pools.values.flatMap { $0 }
    }

    @Test func keyPressReachesThePlayer() throws {
        _ = NSApplication.shared
        var mods = ModSettings()
        mods.soundVolume = 0
        mods.install("keys.mechanical")
        let controller = ModsController(openWebViews: { [] })
        controller.apply(mods, featureOn: true)
        let monitor = Mirror(reflecting: controller).children.first { $0.label == "keyMonitor" }?.value
        print("PROBE monitor installed:", String(describing: monitor))
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                     context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!
        NSApp.sendEvent(event)
        print("PROBE after sendEvent sounds:", pools(controller).count, "playing:", pools(controller).filter(\.isPlaying).count)
        NSApp.postEvent(event, atStart: false)
        let next = NSApp.nextEvent(matching: .any, until: .now + 0.5, inMode: .default, dequeue: true)
        print("PROBE dequeued:", String(describing: next?.type), "sounds:", pools(controller).count,
              "playing:", pools(controller).filter(\.isPlaying).count)
        let player = ModSoundPlayer(voice: .mechanical, volume: 0)
        player.play(.key)
        let direct = Mirror(reflecting: player).children.first { $0.label == "pools" }?.value as? [String: [NSSound]] ?? [:]
        print("PROBE direct play playing:", direct.values.flatMap { $0 }.filter(\.isPlaying).count)
    }
}
