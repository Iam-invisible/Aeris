import BrowserCore
import Foundation

// Render the legacy design catalog on the publisher's machine only.
let root = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
var listings = [[String: Any]]()
for mod in ModCatalog.looks {
    var kind = mod.kind.rawValue
    var tags = ["sound"]
    let payload: Data
    switch mod.effect {
    case .style, .filter, .spotifyTheme:
        kind = "style"
        tags = mod.kind == .spotifyTheme ? ["music", "spotify"] :
            mod.kind == .filter ? ["appearance", "reading"] :
            mod.sites.isEmpty ? ["reading", "accessibility"] : mod.sites + ["focus"]
        payload = try encoder.encode(["sites": mod.sites, "css": [mod.css!]])
    case .browserSounds(let voice), .keyboardSounds(let voice):
        let events: [ModSoundEvent] = mod.kind == .keyboardSounds ? [.key, .keyReturn, .keyDelete] : [.tabOpen, .tabClose]
        payload = try encoder.encode(Dictionary(uniqueKeysWithValues: events.map {
            ($0.rawValue, ModSynth.wav(ModSynth.effect($0, voice: voice), sampleRate: ModSynth.effectRate))
        }))
    case .ambience(let type):
        tags += ["focus", "music"]
        payload = ModSynth.wav(ModSynth.ambience(type), sampleRate: ModSynth.ambienceRate)
    case .tool: continue
    }
    try payload.write(to: root.appending(path: mod.id + ".wispmod"))
    listings.append(["id": mod.id, "title": mod.title, "summary": mod.summary, "symbol": mod.symbol,
                     "category": mod.kind.displayName, "kind": kind, "tags": tags])
}
try JSONSerialization.data(withJSONObject: listings, options: .sortedKeys).write(to: root.appending(path: "looks.json"))
