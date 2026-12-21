import Foundation
import Testing
@testable import BrowserCore

@Suite struct ModsTests {
    // MARK: Catalog

    @Test func catalogIdsAreUniqueAndEveryKindHasMods() {
        let ids = ModCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for kind in ModKind.allCases { #expect(!ModCatalog.mods(of: kind).isEmpty, "\(kind) has no mods") }
        for mod in ModCatalog.all {
            #expect(!mod.title.isEmpty && !mod.summary.isEmpty)
            if mod.kind.isForPages { #expect(mod.css?.isEmpty == false) } else { #expect(mod.css == nil) }
        }
    }

    @Test func filtersOnlyTouchTheRootElement() {
        // A filter on any other element would move fixed headers; on the root it doesn't.
        for mod in ModCatalog.mods(of: .filter) {
            #expect(mod.css!.contains("html { filter:"), "\(mod.id)")
        }
    }

    // MARK: Settings

    @Test func pageStylesMixButOneAtATimeKindsReplaceEachOther() {
        var settings = ModSettings()
        settings.set("style.highlighter", on: true)
        settings.set("style.still", on: true)
        settings.set("filter.warm", on: true)
        settings.set("filter.grayscale", on: true)
        settings.set("keys.soft", on: true)
        settings.set("keys.typewriter", on: true)
        #expect(settings.isOn("style.highlighter") && settings.isOn("style.still"))
        #expect(!settings.isOn("filter.warm") && settings.isOn("filter.grayscale"))
        #expect(settings.active(.keyboardSounds)?.id == "keys.typewriter")
        #expect(settings.active(.ambience) == nil)
        #expect(settings.pageMods.map(\.id) == ["style.highlighter", "style.still", "filter.grayscale"])
    }

    @Test func toggleAndTurnAllOff() {
        var settings = ModSettings()
        settings.toggle("ambience.rain")
        #expect(settings.isOn("ambience.rain") && settings.hasAnyOn)
        settings.toggle("ambience.rain")
        #expect(!settings.hasAnyOn)
        settings.toggle("sounds.retro")
        settings.soundVolume = 0.8
        settings.turnAllOff()
        #expect(!settings.hasAnyOn && settings.soundVolume == 0.8)
    }

    @Test func unknownIdsAreIgnoredAndCannotBeTurnedOn() {
        var settings = ModSettings()
        settings.set("gone.mod", on: true)
        #expect(settings.enabledIDs.isEmpty)
        settings.enabledIDs = ["gone.mod", "filter.dim"]
        #expect(settings.enabledMods.map(\.id) == ["filter.dim"])
    }

    @Test func activePicksTheLastOfAKindFromAnOldFile() {
        var settings = ModSettings()
        settings.enabledIDs = ["filter.dim", "filter.neon"]
        #expect(settings.active(.filter)?.id == "filter.neon")
    }

    @Test func decodesMissingAndOutOfRangeValues() throws {
        let empty = try JSONDecoder().decode(ModSettings.self, from: Data("{}".utf8))
        #expect(empty == ModSettings())
        let loud = try JSONDecoder().decode(ModSettings.self, from: Data(#"{"enabledIDs":["keys.soft"],"soundVolume":4}"#.utf8))
        #expect(loud.soundVolume == 1 && loud.isOn("keys.soft") && loud.ambienceVolume == 0.35)
        let settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(settings.mods == ModSettings())
    }

    @Test func roundTrips() throws {
        var settings = ModSettings()
        settings.set("ambience.waves", on: true)
        settings.ambienceVolume = 0.6
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(ModSettings.self, from: data) == settings)
    }

    // MARK: Store: installing

    @Test func installTurnsOnAndUninstallTakesItOut() {
        var settings = ModSettings()
        settings.install("filter.dim")
        #expect(settings.isInstalled("filter.dim") && settings.isOn("filter.dim"))
        settings.install("filter.neon")
        // One filter at a time: the other is off but stays installed.
        #expect(settings.isInstalled("filter.dim") && !settings.isOn("filter.dim") && settings.isOn("filter.neon"))
        settings.uninstall("filter.neon")
        #expect(!settings.isInstalled("filter.neon") && !settings.isOn("filter.neon"))
        #expect(settings.installedMods.map(\.id) == ["filter.dim"])
        settings.install("not.a.mod")
        #expect(settings.installedIDs == ["filter.dim"])
    }

    @Test func turningOnInstallsAndTurningOffKeepsItInstalled() {
        var settings = ModSettings()
        settings.set("keys.bubbles", on: true)
        #expect(settings.isInstalled("keys.bubbles"))
        settings.set("keys.bubbles", on: false)
        #expect(settings.isInstalled("keys.bubbles") && !settings.hasAnyOn)
        settings.install("style.still")
        settings.turnAllOff()
        #expect(settings.installedMods.count == 2 && !settings.hasAnyOn)
    }

    @Test func modsOnBeforeTheStoreCountAsInstalled() throws {
        let old = try JSONDecoder().decode(ModSettings.self, from: Data(#"{"enabledIDs":["keys.soft","filter.dim"]}"#.utf8))
        #expect(old.installedIDs == ["keys.soft", "filter.dim"])
        let both = try JSONDecoder().decode(ModSettings.self,
                                            from: Data(#"{"installedIDs":["style.still"],"enabledIDs":["keys.soft"]}"#.utf8))
        #expect(both.installedIDs == ["style.still", "keys.soft"])
    }

    // MARK: Store: browsing

    @Test func searchMatchesTitleKindAndSite() {
        #expect(ModCatalog.search("").count == ModCatalog.all.count)
        #expect(Set(ModCatalog.search("youtube").map(\.id))
            == ["style.youtubeCalmThumbnails", "style.youtubeNoComments", "style.youtubeNoEndCards"])
        #expect(ModCatalog.search("fire").map(\.id) == ["ambience.fireplace"])
        #expect(Set(ModCatalog.search("keyboard").map(\.id)).isSuperset(of: ModCatalog.mods(of: .keyboardSounds).map(\.id)))
        #expect(ModCatalog.search("RAIN").map(\.id) == ["ambience.rain"])
        #expect(ModCatalog.search("grayscale filter").map(\.id) == ["filter.grayscale"])
        #expect(ModCatalog.search("zzz").isEmpty)
    }

    @Test func featuredChangesDailyAndStaysPutWithinADay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let morning = Date(timeIntervalSince1970: 1_765_000_000)
        let later = morning.addingTimeInterval(3600)
        let tomorrow = morning.addingTimeInterval(86_400)
        #expect(ModCatalog.featured(on: morning, calendar: calendar) == ModCatalog.featured(on: later, calendar: calendar))
        #expect(ModCatalog.featured(on: morning, calendar: calendar) != ModCatalog.featured(on: tomorrow, calendar: calendar))
    }

    @Test func spotlightLeadsWithTodaysModAndMixesKinds() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSince1970: 1_765_000_000)
        for day in 0..<80 {
            let date = start.addingTimeInterval(Double(day) * 86_400)
            let mods = ModCatalog.spotlight(on: date, calendar: calendar)
            #expect(mods.count == 5 && mods.first == ModCatalog.featured(on: date, calendar: calendar))
            #expect(Set(mods.map(\.kind)).count == 5)
        }
        #expect(ModCatalog.spotlight(on: start, calendar: calendar) == ModCatalog.spotlight(on: start.addingTimeInterval(3600), calendar: calendar))
        #expect(ModCatalog.spotlight(on: start, calendar: calendar) != ModCatalog.spotlight(on: start.addingTimeInterval(86_400), calendar: calendar))
    }

    @Test func suggestionsFollowWhatYouHave() {
        // The everyday tools everyone starts with aren't a hint.
        var settings = BrowserSettings()
        settings.startWithEverydayTools()
        #expect(settings.suggestedMods() == nil)
        settings.mods.install("ambience.fireplace")
        let picks = settings.suggestedMods()
        #expect(picks?.because.map(\.id) == ["ambience.fireplace"])
        #expect(Set(picks?.mods.map(\.id) ?? []) == ["keys.wood", "sounds.wood", "filter.sepia"])
        settings.mods.install("ambience.rain")
        settings.mods.install("ambience.waves")
        let more = settings.suggestedMods(limit: 2)
        #expect(more?.mods.count == 2 && more?.mods.allSatisfy { !settings.isInstalled($0) } == true)
        #expect(more?.mods.contains { $0.id == "keys.soft" } == true) // two of its collection are installed
    }

    @Test func storeDetailsAreHonest() {
        let still = ModCatalog.mod(id: "style.still")!
        #expect(still.worksOn == "Every site" && still.sizeDescription.hasSuffix("bytes of CSS"))
        #expect(ModCatalog.mod(id: "style.wikipediaBook")!.worksOn == "wikipedia.org")
        let rain = ModCatalog.mod(id: "ambience.rain")!
        #expect(rain.worksOn == "Aeris" && rain.sizeDescription == "Made on your Mac")
        #expect(Set(ModCatalog.all.map(\.symbol)).count == ModCatalog.all.count)
    }

    @Test func collectionsPointAtRealModsAndMixKinds() {
        #expect(Set(ModCollection.all.map(\.id)).count == ModCollection.all.count)
        for collection in ModCollection.all {
            #expect(collection.mods.count == collection.modIDs.count, "\(collection.id) names a mod that doesn't exist")
            #expect(collection.mods.count >= 3)
        }
        #expect(ModCollection.collection(id: "calm")?.title == "Calm the web")
        for kind in ModKind.allCases { #expect(!kind.storeBlurb.isEmpty && !kind.singularName.isEmpty) }
    }

    @Test func waveformPeaks() {
        #expect(ModSynth.peaks([], count: 10).isEmpty)
        #expect(ModSynth.peaks([0, 0.5, -1, 0.25], count: 2) == [0.5, 1])
        #expect(ModSynth.peaks([0.3], count: 4) == [0.3, 0.3, 0.3, 0.3])
        for mod in ModCatalog.all {
            let sample = ModSynth.sample(for: mod)
            #expect(sample.isEmpty == ![ModKind.browserSounds, .keyboardSounds, .ambience].contains(mod.kind), "\(mod.id)")
            #expect(ModSynth.peaks(sample, count: 96).allSatisfy { $0 >= 0 && $0 <= 1 })
        }
    }

    // MARK: Stylesheets

    @Test func sheetsGroupBySiteAndPagesGetTheirs() {
        let mods = ["style.highlighter", "style.youtubeCalmThumbnails", "style.wikipediaBook", "filter.dim"]
            .compactMap(ModCatalog.mod(id:))
        let sheets = ModStylesheets.sheets(for: mods)
        #expect(Set(sheets.keys) == [ModStylesheets.everySite, "youtube.com", "wikipedia.org"])
        #expect(sheets[ModStylesheets.everySite]!.contains("::selection"))
        #expect(sheets[ModStylesheets.everySite]!.contains("brightness(0.82)"))

        let youtube = ModStylesheets.css(forHost: "www.youtube.com", in: sheets)
        #expect(youtube.contains("grayscale(1)") && youtube.contains("::selection") && !youtube.contains("mw-parser-output"))
        let wiki = ModStylesheets.css(forHost: "en.wikipedia.org", in: sheets)
        #expect(wiki.contains("mw-parser-output") && !wiki.contains("ytd-thumbnail"))
        let other = ModStylesheets.css(forHost: "notyoutube.com", in: sheets)
        #expect(!other.contains("ytd-thumbnail") && other.contains("::selection"))
    }

    @Test func noPageModsMeansNoSheets() {
        #expect(ModStylesheets.sheets(for: []).isEmpty)
        #expect(ModStylesheets.sheets(for: [ModCatalog.mod(id: "keys.soft")!]).isEmpty)
        #expect(ModStylesheets.css(forHost: "example.com", in: [:]).isEmpty)
    }

    // MARK: Sounds

    @Test func everyVoiceMakesEveryEventShortAndUnclipped() {
        for voice in ModVoice.allCases {
            for event in ModSoundEvent.allCases {
                let samples = ModSynth.effect(event, voice: voice)
                let seconds = Double(samples.count) / Double(ModSynth.effectRate)
                #expect(seconds > 0.01 && seconds < 1.2, "\(voice) \(event): \(seconds) s")
                let peak = samples.map(abs).max() ?? 0
                #expect(abs(peak - 0.7) < 0.001, "\(voice) \(event) peaks at \(peak)")
                #expect(abs(samples.last ?? 1) < 0.01, "\(voice) \(event) ends with a click")
            }
        }
    }

    @Test func keySoundsStartRightAway() {
        // No silence before the click: a tenth of the peak within 2 ms of the key going down.
        for voice in ModVoice.allCases {
            for event in [ModSoundEvent.key, .keyReturn, .keyDelete] {
                let samples = ModSynth.effect(event, voice: voice)
                let onset = samples.firstIndex { abs($0) >= 0.07 } ?? samples.count
                #expect(onset < ModSynth.effectRate * 2 / 1000, "\(voice) \(event) starts after \(onset) samples")
            }
        }
    }

    @Test func keyVariantsDifferButAreRepeatable() {
        let first = ModSynth.effect(.key, voice: .bubbles, variant: 0)
        #expect(first == ModSynth.effect(.key, voice: .bubbles, variant: 0))
        #expect(first != ModSynth.effect(.key, voice: .bubbles, variant: 1))
        #expect(ModSynth.effect(.key, voice: .soft, variant: 5) == ModSynth.effect(.key, voice: .soft, variant: 1))
        #expect(ModSynth.effect(.key, voice: .soft, variant: -1) == ModSynth.effect(.key, voice: .soft, variant: 3))
    }

    @Test func everyVoiceAndLoopSoundsDifferent() {
        let keys = ModVoice.allCases.map { ModSynth.effect(.key, voice: $0) }
        let opens = ModVoice.allCases.map { ModSynth.effect(.tabOpen, voice: $0) }
        for i in keys.indices {
            for j in keys.indices where j > i {
                #expect(keys[i] != keys[j] && opens[i] != opens[j], "\(ModVoice.allCases[i]) sounds like \(ModVoice.allCases[j])")
            }
        }
        let loops = ModAmbience.allCases.map { ModSynth.ambience($0, seconds: 1) }
        #expect(Set(loops.map { $0.prefix(2_000).map { Int($0 * 1_000) } }).count == loops.count)
    }

    @Test func mechanicalKeysClickDownAndUp() {
        let key = ModSynth.effect(.key, voice: .mechanical)
        let rate = Double(ModSynth.effectRate)
        func loudest(_ from: Double, _ to: Double) -> Float {
            key[Int(from * rate)..<min(Int(to * rate), key.count)].map(abs).max() ?? 0
        }
        #expect(loudest(0.034, 0.042) < 0.05) // quiet between the two clicks
        #expect(loudest(0.045, 0.05) > 0.1) // the release click
    }

    @Test func pluckedStringsRingAtTheirNote() {
        // The string repeats itself once per period: the strongest self-match lands at 44100 / 440 ≈ 100 samples.
        let string = ModSynth.pluck(440, seconds: 0.3, seed: 1)
        let window = Array(string[2_000..<8_000])
        func match(_ lag: Int) -> Float { (0..<(window.count - lag)).reduce(0) { $0 + window[$1] * window[$1 + lag] } }
        let best = (60...200).max { match($0) < match($1) }
        #expect(best.map { abs($0 - 100) <= 1 } == true, "period \(String(describing: best))")
    }

    @Test func ambienceLoopsWithoutASeam() {
        for kind in ModAmbience.allCases {
            let loop = ModSynth.ambience(kind, seconds: 4)
            #expect(loop.count == 4 * ModSynth.ambienceRate)
            #expect((loop.map(abs).max() ?? 0) <= 0.9001)
            // The jump from the last sample back to the first is no bigger than the loop's usual sample-to-sample step.
            let steps = zip(loop, loop.dropFirst()).map { abs($1 - $0) }
            let typical = steps.sorted()[steps.count * 99 / 100]
            #expect(abs(loop[0] - loop[loop.count - 1]) <= typical, "\(kind) has a seam")
            #expect(loop == ModSynth.ambience(kind, seconds: 4))
        }
    }

    @Test func wavHeaderAndSamples() {
        let data = ModSynth.wav([0, 1, -1, 2], sampleRate: 44_100)
        #expect(data.count == 44 + 8)
        #expect(String(decoding: data[0..<4], as: UTF8.self) == "RIFF")
        #expect(String(decoding: data[8..<12], as: UTF8.self) == "WAVE")
        func u32(_ at: Int) -> UInt32 { data[at..<at + 4].enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * $1.offset) } }
        func i16(_ at: Int) -> Int16 { Int16(bitPattern: UInt16(data[at]) | UInt16(data[at + 1]) << 8) }
        #expect(u32(4) == 36 + 8)
        #expect(u32(24) == 44_100)
        #expect(u32(40) == 8)
        #expect(i16(44) == 0 && i16(46) == Int16.max && i16(48) == -Int16.max && i16(50) == Int16.max)
    }

    // MARK: Discovery

    @Test func modsToolNeedsTheFeature() {
        #expect(WispTool.mods.requiredFeature == .mods)
        #expect(!WispTool.mods.needsPage)
        #expect(ModToolGroup.extras.settingsTools.contains(.feature(.mods)))
        #expect(!BrowserFeature.mods.isOptIn)
    }
}
