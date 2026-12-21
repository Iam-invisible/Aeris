import AppKit
import BrowserCore
import WebKit

/// Installed page effects run in separate WebKit worlds. No downloaded code runs in private tabs.
@MainActor
final class ModEffects {
    struct Script: Decodable {
        let script: String
        let undo: String
    }
    // WebKit reuses a named world only while the previous instance is alive. Teardown
    // needs that same global object, even when the last evaluation finished hours ago.
    private var worlds: [String: WKContentWorld] = [:]
    private func world(_ id: String) -> WKContentWorld {
        if let world = worlds[id] { return world }
        let created = WKContentWorld.world(name: id)
        worlds[id] = created
        return created
    }

    private var automatic: [String: Script] = [:]
    private var undo: [String: String] = [:]
    private var sounds: [String: NSSound] = [:]
    private var monitor: Any?
    private var ambience: NSSound?
    private var bangs: [String: String] = [:]

    func search(_ input: String) -> URL? {
        let parts = input.split(separator: " ", maxSplits: 1)
        guard parts.count == 2, let base = bangs[String(parts[0])],
              let text = String(parts[1]).addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: base + text)
    }

    func add(_ item: StoreListing, data: Data, pages: [WKWebView]) throws {
        switch item.kind {
        case .style, .automatic:
            let script: Script
            if item.kind == .style {
                let style = try JSONDecoder().decode([String: [String]].self, from: data)
                let json = String(decoding: try JSONEncoder().encode(style), as: UTF8.self)
                script = Script(script: """
                    (() => {
                      const {sites,css} = \(json);
                      if (sites.length && !sites.some(s => location.hostname === s || location.hostname.endsWith('.'+s))) return;
                      globalThis.sheet?.remove();
                      const node = document.createElement('style');
                      node.textContent = css[0];
                      document.documentElement.appendChild(node);
                      globalThis.sheet = node;
                    })()
                    """, undo: "globalThis.sheet?.remove(); globalThis.sheet = null")
            } else { script = try JSONDecoder().decode(Script.self, from: data) }
            automatic[item.id] = script
            undo[item.id] = script.undo
            for page in pages { apply(item.id, script.script, to: page) }
        case .search: bangs = try JSONDecoder().decode([String: String].self, from: data)
        case .ambience:
            ambience = NSSound(data: data)
            ambience?.loops = true
            ambience?.volume = 0.32
            if NSApp.isActive { ambience?.play() }
        case .keyboardSounds, .browserSounds:
            for (name, bytes) in try JSONDecoder().decode([String: Data].self, from: data) {
                sounds[name] = NSSound(data: bytes)
            }
            if item.kind == .keyboardSounds {
                monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                    let key = event.keyCode
                    if !event.isARepeat && event.modifierFlags.isDisjoint(with: [.command, .control]) {
                        MainActor.assumeIsolated { self?.play(key == 36 ? "keyReturn" : key == 51 ? "keyDelete" : "key") }
                    }
                    return event
                }
            }
        case .action, .native, .rules: break
        }
    }

    func activate(_ active: Bool) {
        if active { ambience?.resume() } else { ambience?.pause() }
    }

    func play(_ name: String) {
        guard let sound = sounds[name] else { return }
        sound.stop()
        sound.volume = 0.45
        sound.play()
    }

    func loaded(_ page: WKWebView) {
        for (id, script) in automatic { apply(id, script.script, to: page) }
    }

    func run(_ item: StoreListing, data: Data, page: WKWebView) async throws {
        let script = try JSONDecoder().decode(Script.self, from: data)
        undo[item.id] = script.undo
        let result = try await page.evaluateJavaScript(script.script, in: nil, contentWorld: world(item.id))
        if result as? Bool == false { throw EffectError.unsupported }
    }

    enum EffectError: LocalizedError {
        case unsupported
        var errorDescription: String? { "This page doesn’t contain the content this mod needs." }
    }

    private func apply(_ id: String, _ script: String, to page: WKWebView) {
        guard !script.isEmpty, let scheme = page.url?.scheme, ["https", "http"].contains(scheme) else { return }
        page.evaluateJavaScript(script, in: nil, in: world(id), completionHandler: nil)
    }

    func remove(_ item: StoreListing, pages: [WKWebView]) async {
        automatic[item.id] = nil
        if let code = undo.removeValue(forKey: item.id), let world = worlds.removeValue(forKey: item.id), !code.isEmpty {
            for page in pages {
                _ = try? await page.evaluateJavaScript(code + ";true", in: nil, contentWorld: world)
            }
        }
        switch item.kind {
        case .keyboardSounds, .browserSounds:
            if item.kind == .keyboardSounds, let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
            let keys = item.kind == .keyboardSounds ? ["key", "keyReturn", "keyDelete"] : ["tabOpen", "tabClose"]
            for key in keys { sounds.removeValue(forKey: key)?.stop() }
        case .ambience: ambience?.stop(); ambience = nil
        case .search: bangs = [:]
        default: break
        }
    }
}
