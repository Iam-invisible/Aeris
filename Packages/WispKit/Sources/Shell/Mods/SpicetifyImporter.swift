import AppKit
import BrowserCore
import DesignSystem

/// Imports a Spicetify theme someone downloaded (a folder from spicetify-themes or the Marketplace's GitHub) as
/// Wisp's imported Spotify theme: its `color.ini` and `user.css`, read once and kept in settings. Anything else in the
/// folder (`theme.js`, images, extensions) is left alone; `SpicetifyTheme` says why.
@MainActor
enum SpicetifyImporter {
    /// Asks for the theme's folder (or a file in it), then imports it and turns it on. Its CSS is translated for the
    /// web player with `classMap` when the Marketplace has fetched one (and again the next time it does).
    static func chooseAndImport(into settings: SettingsStore, classMap: SpicetifyClassMap? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Import"
        panel.message = "Choose a Spicetify theme's folder, the one with color.ini and user.css in it."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let folder = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
        guard var theme = read(folder) else {
            Task {
                _ = await WispAlertCenter.run(
                    WispAlert("No Spicetify theme there",
                              message: "\(Brand.name) looks for a color.ini or a user.css in the folder you pick. Pick the theme's own folder, like “Sleek” or “Dribbblish”, not the folder of every theme.",
                              actions: [.init("OK", role: .primary)]),
                    in: NSApp.keyWindow)
            }
            return
        }
        theme.translate(with: classMap)
        withMotion(settings.settings.motion) {
            settings.update { $0.mods.importSpotifyTheme(theme) }
        }
    }

    /// The theme in `folder`, or nil when it has neither file. File names are matched without regard to case.
    static func read(_ folder: URL) -> SpicetifyTheme? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        func text(_ name: String) -> String? {
            guard let match = names.first(where: { $0.lowercased() == name }) else { return nil }
            let file = folder.appendingPathComponent(match)
            guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 2_000_000,
                  let data = try? Data(contentsOf: file) else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        return SpicetifyTheme(name: folder.lastPathComponent, colorINI: text("color.ini"), userCSS: text("user.css"))
    }
}
