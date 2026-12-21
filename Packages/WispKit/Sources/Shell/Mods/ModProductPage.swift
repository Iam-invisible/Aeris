import BrowserCore
import DesignSystem
import SwiftUI

/// A mod's own page in the store, like an app's page in the App Store: back, its picture big and moving (drag across
/// a filter to compare), the tile with Get, a way to try it (a field to type in for keyboard sounds, the real waveform
/// for every sound), an info strip (kind, where it works, size, price), what it does, and more of its kind.
struct ModProductPage: View {
    let mod: Mod
    let actions: ModStoreActions
    let installing: Set<String>
    let backTitle: String
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Button(action: back) {
                Label(backTitle, systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.wispLink)

            ModStage(mod: mod, actions: actions)
            header
            ModTryOut(mod: mod, actions: actions)
            infoStrip
            section("About") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(mod.summary)
                        .font(.system(size: 14))
                    Text(mod.kind.storeBlurb)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    ForEach(notes, id: \.self) { note in
                        Text(note)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 640, alignment: .leading)
            }
            let more = moreLikeIt.filter { $0.id != mod.id }
            if !more.isEmpty {
                ModShelf(title: moreTitle, subtitle: mod.kind.isOneAtATime ? "One at a time" : "Mix as many as you like",
                         items: more, cardWidth: 248) {
                    ModCard(mod: $0, actions: actions, isInstalling: installing.contains($0.id))
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 22) {
            ModArtwork(mod: mod, size: 92)
            VStack(alignment: .leading, spacing: 5) {
                Text(mod.title)
                    .wispTitleFont(30)
                    .accessibilityAddTraits(.isHeader)
                Text(mod.toolGroup.map { "\($0.displayName) tool · Built into \(Brand.name)" }
                     ?? "\(mod.kind.singularName) · \(mod.worksOn)")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    ModGetButton(mod: mod, actions: actions, isInstalling: installing.contains(mod.id), large: true, prominent: true)
                    if actions.isInstalled(mod) {
                        Button("Uninstall") { actions.uninstall(mod) }
                            .buttonStyle(.wispLink)
                    }
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
    }

    private var infoStrip: some View {
        HStack(alignment: .top, spacing: 0) {
            info("KIND", mod.kind.singularName,
                 mod.toolGroup?.displayName ?? (mod.kind.isOneAtATime ? "One at a time" : "Mix and match"))
            WispDivider(.vertical).frame(height: 46)
            info("WORKS ON", mod.worksOn, mod.kind.isForPages ? "Pages" : "While you browse")
            WispDivider(.vertical).frame(height: 46)
            info("SIZE", mod.sizeDescription, "Nothing to download")
            WispDivider(.vertical).frame(height: 46)
            info("PRICE", "Free", "Built into \(Brand.name)")
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { WispDivider() }
        .overlay(alignment: .bottom) { WispDivider() }
    }

    private func info(_ eyebrow: String, _ value: String, _ caption: String) -> some View {
        VStack(spacing: 3) {
            Text(eyebrow)
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(caption)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// Lines under About: what getting it also does, or what uninstalling it affects.
    private var notes: [String] {
        let current = actions.settings.settings
        var notes: [String] = []
        let missing = current.missingRequirements(of: mod).map(\.displayName)
        if !missing.isEmpty {
            notes.append(actions.isInstalled(mod)
                ? "It needs \(Self.list(missing)) to work. Get \(missing.count == 1 ? "it" : "them") from Tools."
                : "Getting it also gets \(Self.list(missing)), which it needs.")
        }
        let dependents = current.dependents(of: mod).map(\.title)
        if !dependents.isEmpty { notes.append("\(Self.list(dependents)) \(dependents.count == 1 ? "needs" : "need") it to work.") }
        if mod.kind == .spotifyTheme {
            notes.append("Open open.spotify.com in a tab to see it. It changes only how Spotify looks: your music, account and the mini player work as before.")
        }
        if mod.id == ModCatalog.importedSpotifyThemeID, let theme = current.mods.importedSpotifyTheme, !theme.userCSS.isEmpty {
            notes.append(theme.translatedCSS == nil
                ? "Its user.css was written for Spotify's desktop app. \(Brand.name) translates its class names for the web player once the Spicetify Marketplace has loaded on the Spotify themes page."
                : "Its user.css was written for Spotify's desktop app and translated for the web player. Parts that need the theme's script, or that Spotify has since renamed, stay as Spotify has them.")
        }
        if mod.id.hasPrefix(ModCatalog.spotifySnippetPrefix) {
            notes.append("A Spicetify snippet from the Marketplace. Open open.spotify.com in a tab to see it; mix it with any Spotify theme.")
        }
        if mod.kind.isOneAtATime, let active = current.mods.active(mod.kind), active.id != mod.id {
            notes.append("Turning it on turns off \(active.title). Both stay installed.")
        }
        return notes
    }

    private static func list(_ names: [String]) -> String {
        names.count < 2 ? names.joined() : names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// The rest of its tool group, or of its kind.
    private var moreLikeIt: [Mod] {
        mod.toolGroup.map(ModCatalog.tools(in:)) ?? ModCatalog.mods(of: mod.kind)
    }

    private var moreTitle: String {
        if let group = mod.toolGroup { return "More \(group.displayName.lowercased()) tools" }
        return mod.kind == .spotifyTheme ? "More Spotify themes" : "More \(mod.kind.displayName.lowercased())"
    }
}

/// The top of a product page: the mod's picture, wide and moving. A filter's is a page you drag a line across.
private struct ModStage: View {
    let mod: Mod
    let actions: ModStoreActions
    /// Where a filter's line is while it's yours; nil while it sweeps by itself.
    @State private var split: CGFloat?
    @Environment(\.modStageInView) private var visible

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack {
            ModSceneBackdrop(mod: mod)
            if mod.kind == .filter {
                GeometryReader { proxy in
                    Group {
                        if let split { ModFilterPage(id: mod.id, split: split) } else { ModScene(mod: mod, isLive: visible) }
                    }
                    .overlay {
                        Color.clear
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { split = $0.location.x / max(proxy.size.width, 1) })
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Before and after")
                .accessibilityValue("\(Int((1 - (split ?? 0.5)) * 100)) percent filtered")
                .accessibilityAdjustableAction { direction in
                    split = min(max((split ?? 0.5) + (direction == .increment ? -0.1 : 0.1), 0), 1)
                }
            } else {
                ModScene(mod: mod, isLive: visible)
                    .padding(.top, mod.sceneFillsBanner ? 0 : 20)
            }
        }
        .frame(height: 320)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            if mod.kind == .filter { caption }
        }
        .overlay(alignment: .bottomLeading) {
            if mod.isSound { ModPlayBadge(mod: mod, actions: actions, size: 44).padding(18) }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
    }

    private var caption: some View {
        Label("Drag to compare", systemImage: "arrow.left.and.right")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(.black.opacity(0.55)))
            .padding(.bottom, 14)
            .opacity(split == nil ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Trying a mod before getting it: a field to type in for keyboard sounds, the waveform for every sound, and the
/// color schemes of an imported Spotify theme. Nothing for mods whose picture says it all.
private struct ModTryOut: View {
    let mod: Mod
    let actions: ModStoreActions
    @State private var typed = ""

    var body: some View {
        if mod.isSound {
            VStack(alignment: .leading, spacing: 14) {
                if mod.kind == .keyboardSounds { typing }
                HStack(spacing: 18) {
                    ModWaveform(mod: mod, isPlaying: actions.isPlaying(mod))
                        .frame(height: 56)
                    ModListenButton(mod: mod, actions: actions)
                        .frame(width: 64, alignment: .leading)
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.04)))
        } else if mod.id == ModCatalog.importedSpotifyThemeID,
                  let theme = actions.settings.settings.mods.importedSpotifyTheme, theme.schemes.count > 1 {
            HStack(spacing: 12) {
                Text("Color scheme")
                Picker("Color scheme", selection: Binding(
                    get: { theme.scheme.name },
                    set: { name in actions.settings.update { $0.mods.pickSpotifyScheme(name) } })) {
                    ForEach(theme.schemes, id: \.name) { Text($0.name).tag($0.name) }
                }
                .labelsHidden()
                .frame(width: 200)
            }
        }
    }

    /// The keyboard sounds that are on already play for every key, this field's too, so the field stays quiet then
    /// rather than playing two sounds at once.
    @ViewBuilder
    private var typing: some View {
        let settings = actions.settings.settings
        let active = settings.isEnabled(.mods) ? settings.mods.active(.keyboardSounds) : nil
        if let active, active.id != mod.id {
            Text("Turn off \(active.title) to try this one by typing.")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
        } else {
            TextField("Try it: type something here", text: $typed)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .onChange(of: typed) { old, new in
                    if active == nil { actions.preview.type(new.count < old.count ? .keyDelete : .key, with: mod, settings: settings.mods) }
                }
                .onSubmit {
                    if active == nil { actions.preview.type(.keyReturn, with: mod, settings: settings.mods) }
                }
        }
    }
}

/// The real shape of a sound mod: its samples from `ModSynth`, as bars. Made off the main thread when shown.
struct ModWaveform: View {
    let mod: Mod
    let isPlaying: Bool
    @State private var peaks: [Float] = []

    var body: some View {
        Canvas { context, size in
            guard !peaks.isEmpty else { return }
            let step = size.width / CGFloat(peaks.count)
            let bar = max(step * 0.55, 1)
            for (index, peak) in peaks.enumerated() {
                let height = max(CGFloat(peak) * size.height, 2)
                let rect = CGRect(x: CGFloat(index) * step + (step - bar) / 2, y: (size.height - height) / 2,
                                  width: bar, height: height)
                let quiet = peak < 0.03 // the gaps between sounds: a faint baseline, not a row of dashes
                context.fill(Path(roundedRect: rect, cornerRadius: bar / 2),
                             with: .color(WispPalette.ink.opacity(quiet ? 0.12 : isPlaying ? 0.85 : 0.5)))
            }
        }
        .task(id: mod.id) {
            let mod = mod
            peaks = await Task.detached(priority: .userInitiated) {
                ModSynth.peaks(ModSynth.sample(for: mod), count: 96)
            }.value
        }
        .accessibilityHidden(true)
    }
}
