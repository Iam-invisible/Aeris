import Foundation

/// Finds Firefox-format profiles (Firefox, Zen) from `profiles.ini`, falling back to scanning `Profiles/`.
/// Only profiles with a `places.sqlite` are returned; the one marked as an install's default comes first.
enum FirefoxProfiles {
    static func find(in root: URL) -> [BrowserProfile] {
        let fm = FileManager.default
        var profiles: [BrowserProfile] = []
        var seen = Set<String>()
        var defaults = Set<String>()

        func add(_ folder: URL, name: String) {
            let path = folder.standardizedFileURL.path
            guard !seen.contains(path), fm.fileExists(atPath: folder.appendingPathComponent("places.sqlite").path)
            else { return }
            seen.insert(path)
            profiles.append(BrowserProfile(name: name, folder: folder))
        }

        if let text = try? String(contentsOf: root.appendingPathComponent("profiles.ini"), encoding: .utf8) {
            let sections = parseINI(text)
            for section in sections where section.name.hasPrefix("Install") {
                if let path = section.values["Default"] { defaults.insert(path) }
            }
            for section in sections where section.name.hasPrefix("Profile") {
                guard let path = section.values["Path"] else { continue }
                let relative = section.values["IsRelative"] != "0"
                let folder = relative ? root.appendingPathComponent(path, isDirectory: true)
                                      : URL(fileURLWithPath: path, isDirectory: true)
                if section.values["Default"] == "1" && defaults.isEmpty { defaults.insert(path) }
                let name = section.values["Name"] ?? folder.lastPathComponent
                // Install defaults are matched by path, so remember which folder each one is.
                add(folder, name: name)
                if defaults.contains(path), let index = profiles.firstIndex(where: { $0.folder == folder }) {
                    profiles.insert(profiles.remove(at: index), at: 0)
                }
            }
        }

        let scanned = root.appendingPathComponent("Profiles", isDirectory: true)
        for child in ((try? fm.contentsOfDirectory(atPath: scanned.path)) ?? []).sorted() {
            add(scanned.appendingPathComponent(child, isDirectory: true), name: displayName(forFolder: child))
        }
        return profiles
    }

    /// "abcd1234.default-release" → "default-release".
    private static func displayName(forFolder folder: String) -> String {
        guard let dot = folder.firstIndex(of: ".") else { return folder }
        let rest = folder[folder.index(after: dot)...]
        return rest.isEmpty ? folder : String(rest)
    }

    struct Section {
        var name: String
        var values: [String: String]
    }

    static func parseINI(_ text: String) -> [Section] {
        var sections: [Section] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix(";") || line.hasPrefix("#") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                sections.append(Section(name: String(line.dropFirst().dropLast()), values: [:]))
            } else if let equals = line.firstIndex(of: "="), !sections.isEmpty {
                let key = line[..<equals].trimmingCharacters(in: .whitespaces)
                let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
                sections[sections.count - 1].values[key] = value
            }
        }
        return sections
    }
}
