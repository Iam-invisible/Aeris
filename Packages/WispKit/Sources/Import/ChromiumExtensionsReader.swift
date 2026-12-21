import Foundation

/// Lists the Chrome Web Store extensions in a Chromium-family profile from `Preferences` and
/// `Secure Preferences` (`extensions.settings`). Built-in, default-installed, policy and unpacked extensions
/// are left out: Wisp reinstalls from the store, so only store extensions can come along.
enum ChromiumExtensionsReader {
    static func read(profile: URL) -> [ImportedExtension] {
        var settings: [String: [String: Any]] = [:]
        for file in ["Preferences", "Secure Preferences"] {
            guard let data = try? Data(contentsOf: profile.appendingPathComponent(file)),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = (json["extensions"] as? [String: Any])?["settings"] as? [String: Any] else { continue }
            for (id, value) in entries {
                guard let value = value as? [String: Any] else { continue }
                settings[id, default: [:]].merge(value) { _, new in new }
            }
        }

        var result: [ImportedExtension] = []
        for (id, entry) in settings where isStoreExtension(id: id, entry: entry) {
            let manifest = entry["manifest"] as? [String: Any] ?? [:]
            result.append(ImportedExtension(id: id, name: name(id: id, manifest: manifest, entry: entry, profile: profile),
                                            isEnabled: isEnabled(entry)))
        }
        return result.sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
    }

    /// Chrome Web Store ids are 32 letters from a to p.
    static func isStoreID(_ id: String) -> Bool {
        id.count == 32 && id.allSatisfy { ("a"..."p").contains($0) }
    }

    // Chromium's ManifestLocation values (extensions/common/mojom/manifest.mojom).
    private static let internalLocation = 1
    private static let excludedLocations: Set<Int> = [
        4,  // unpacked
        5,  // component
        7,  // external policy download
        8,  // command line
        9,  // external policy
        10, // external component
    ]

    static func isStoreExtension(id: String, entry: [String: Any]) -> Bool {
        guard isStoreID(id) else { return false }
        if entry["was_installed_by_default"] as? Bool == true || entry["was_installed_by_oem"] as? Bool == true {
            return false
        }
        let location = (entry["location"] as? NSNumber)?.intValue
        if let location, excludedLocations.contains(location) { return false }
        let manifest = entry["manifest"] as? [String: Any] ?? [:]
        // Themes and Chrome apps aren't extensions Wisp can run.
        if manifest["theme"] != nil || manifest["app"] != nil { return false }
        if entry["from_webstore"] as? Bool == true { return true }
        if location == internalLocation, let update = manifest["update_url"] as? String,
           update.contains("clients2.google.com/service/update2/crx") { return true }
        return false
    }

    /// Newer Chromium stores `disable_reasons` (a list, or a bit mask in older builds; empty/0 means enabled).
    /// Older builds used `state` (1 = enabled).
    static func isEnabled(_ entry: [String: Any]) -> Bool {
        if let reasons = entry["disable_reasons"] as? [Any] { return reasons.isEmpty }
        if let mask = entry["disable_reasons"] as? NSNumber { return mask.intValue == 0 }
        if let state = entry["state"] as? NSNumber { return state.intValue == 1 }
        return true
    }

    /// The manifest's name, resolving `__MSG_key__` placeholders from the extension's own `_locales` folder.
    private static func name(id: String, manifest: [String: Any], entry: [String: Any], profile: URL) -> String {
        guard let raw = manifest["name"] as? String, !raw.isEmpty else { return id }
        guard raw.hasPrefix("__MSG_"), raw.hasSuffix("__") else { return raw }
        let key = String(raw.dropFirst(6).dropLast(2)).lowercased()
        let messages = localeMessages(id: id, manifest: manifest, entry: entry, profile: profile)
        for (name, value) in messages where name.lowercased() == key {
            if let message = (value as? [String: Any])?["message"] as? String, !message.isEmpty { return message }
        }
        return id
    }

    private static func localeMessages(id: String, manifest: [String: Any], entry: [String: Any],
                                       profile: URL) -> [String: Any] {
        var folders: [URL] = []
        let extensions = profile.appendingPathComponent("Extensions", isDirectory: true)
        if let path = entry["path"] as? String, !path.hasPrefix("/") {
            folders.append(extensions.appendingPathComponent(path, isDirectory: true))
        }
        if let version = manifest["version"] as? String {
            folders.append(extensions.appendingPathComponent(id).appendingPathComponent(version + "_0"))
            folders.append(extensions.appendingPathComponent(id).appendingPathComponent(version))
        }
        let installed = (try? FileManager.default.contentsOfDirectory(atPath: extensions.appendingPathComponent(id).path)) ?? []
        folders += installed.sorted().reversed().map { extensions.appendingPathComponent(id).appendingPathComponent($0) }

        var locales = ["en", "en_US", "en_GB"]
        if let preferred = manifest["default_locale"] as? String { locales.insert(preferred, at: 0) }
        for folder in folders {
            for locale in locales {
                let file = folder.appendingPathComponent("_locales/\(locale)/messages.json")
                guard var data = try? Data(contentsOf: file) else { continue }
                if data.starts(with: [0xEF, 0xBB, 0xBF]) { data = data.dropFirst(3) }
                if let json = try? JSONSerialization.jsonObject(with: data, options: [.json5Allowed]) as? [String: Any] {
                    return json
                }
            }
        }
        return [:]
    }
}
