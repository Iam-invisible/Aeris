import Foundation

/// Rebuilds a Chromium-family browser's open windows and tabs from its SNSS session file
/// (`<profile>/Sessions/Session_<time>`, or `Current Session` in older builds).
///
/// The file is a log of commands (see Chromium's `session_service_commands.cc`) that are replayed in order:
/// tabs get attached to windows, navigations get recorded, tabs and windows get closed. This is best effort:
/// unknown commands are skipped and parsing stops quietly at truncated data.
enum ChromiumSessionReader {
    // Command ids from session_service_commands.cc.
    private enum Command: UInt8 {
        case setTabWindow = 0
        case setTabIndexInWindow = 2
        case updateTabNavigation = 6
        case setSelectedNavigationIndex = 7
        case setSelectedTabInIndex = 8
        case setPinnedState = 12
        case tabClosed = 16
        case windowClosed = 17
    }

    private struct Tab {
        var windowID: Int32?
        var index: Int32 = 0
        var selectedNavigation: Int32 = -1
        var pinned = false
        var navigations: [Int32: (url: String, title: String)] = [:]
    }

    /// The newest session file in a profile folder, newest first (so a caller can fall back to older ones).
    static func sessionFiles(in profile: URL) -> [URL] {
        let sessions = profile.appendingPathComponent("Sessions", isDirectory: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: sessions.path)) ?? []
        var files = names.filter { $0.hasPrefix("Session_") }
            .sorted { (Int64($0.dropFirst(8)) ?? 0) > (Int64($1.dropFirst(8)) ?? 0) }
            .map { sessions.appendingPathComponent($0) }
        let legacy = profile.appendingPathComponent("Current Session")
        if FileManager.default.fileExists(atPath: legacy.path) { files.append(legacy) }
        return files
    }

    /// The windows in the newest session file that has any.
    static func read(profile: URL) -> [ImportedTabGroup] {
        for file in sessionFiles(in: profile) {
            guard let data = try? Data(contentsOf: file) else { continue }
            let windows = read(data)
            if !windows.isEmpty { return windows }
        }
        return []
    }

    static func read(_ data: Data) -> [ImportedTabGroup] {
        let bytes = [UInt8](data)
        // "SNSS" + int32 version (1 or 3).
        guard bytes.count >= 8, bytes[0 ..< 4].elementsEqual("SNSS".utf8) else { return [] }
        let version = PickleReader.uint32(bytes, at: 4)
        guard version == 1 || version == 3 else { return [] }

        var tabs: [Int32: Tab] = [:]
        var windows = Set<Int32>()
        var offset = 8
        while offset + 2 <= bytes.count {
            let size = Int(UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8)
            offset += 2
            guard size >= 1, offset + size <= bytes.count else { break }
            let id = bytes[offset]
            let payload = bytes[(offset + 1) ..< (offset + size)]
            offset += size
            guard let command = Command(rawValue: id) else { continue }
            apply(command, payload: Array(payload), tabs: &tabs, windows: &windows)
        }
        return groups(tabs: tabs, windows: windows)
    }

    private static func apply(_ command: Command, payload: [UInt8], tabs: inout [Int32: Tab], windows: inout Set<Int32>) {
        func int(_ index: Int) -> Int32? {
            let offset = index * 4
            guard offset + 4 <= payload.count else { return nil }
            return Int32(bitPattern: PickleReader.uint32(payload, at: offset))
        }
        switch command {
        case .setTabWindow:
            guard let window = int(0), let tab = int(1) else { return }
            windows.insert(window)
            tabs[tab, default: Tab()].windowID = window
        case .setTabIndexInWindow:
            guard let tab = int(0), let index = int(1) else { return }
            tabs[tab, default: Tab()].index = index
        case .setSelectedNavigationIndex:
            guard let tab = int(0), let index = int(1) else { return }
            tabs[tab, default: Tab()].selectedNavigation = index
        case .setPinnedState:
            // struct { int32 tab_id; bool pinned; } — the bool sits in the first byte after the id.
            guard let tab = int(0), payload.count >= 5 else { return }
            tabs[tab, default: Tab()].pinned = payload[4] != 0
        case .setSelectedTabInIndex:
            break  // Which tab was focused doesn't matter for import.
        case .tabClosed:
            guard let tab = int(0) else { return }
            tabs[tab] = nil
        case .windowClosed:
            guard let window = int(0) else { return }
            windows.remove(window)
        case .updateTabNavigation:
            guard var pickle = PickleReader(payload), let tab = pickle.int32(), let index = pickle.int32(),
                  let url = pickle.string() else { return }
            let title = pickle.string16() ?? ""
            tabs[tab, default: Tab()].navigations[index] = (url, title)
        }
    }

    private static func groups(tabs: [Int32: Tab], windows: Set<Int32>) -> [ImportedTabGroup] {
        var byWindow: [Int32: [(index: Int32, id: Int32, tab: ImportedTab)]] = [:]
        for (id, tab) in tabs {
            guard let window = tab.windowID, windows.contains(window), let navigation = currentNavigation(of: tab),
                  let url = WebURL.make(navigation.url) else { continue }
            let imported = ImportedTab(url: url, title: navigation.title, isPinned: tab.pinned)
            byWindow[window, default: []].append((tab.index, id, imported))
        }
        return byWindow.keys.sorted().compactMap { window in
            let tabs = byWindow[window, default: []].sorted { ($0.index, $0.id) < ($1.index, $1.id) }.map(\.tab)
            return tabs.isEmpty ? nil : ImportedTabGroup(name: nil, tabs: tabs)
        }
    }

    /// The selected navigation, or the closest one before it if that entry was pruned.
    private static func currentNavigation(of tab: Tab) -> (url: String, title: String)? {
        if let exact = tab.navigations[tab.selectedNavigation] { return exact }
        let earlier = tab.navigations.keys.filter { $0 < tab.selectedNavigation }.max()
        if let earlier { return tab.navigations[earlier] }
        return tab.navigations.keys.max().flatMap { tab.navigations[$0] }
    }
}
