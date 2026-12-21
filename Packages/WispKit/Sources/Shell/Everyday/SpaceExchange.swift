import AppKit
import BrowserCore
import DesignSystem
import Study
import UniformTypeIdentifiers

extension BrowserWindowModel {
    private var checkList: SpaceFile<[DailyCheck]> {
        SpaceBoards.file(SpaceBoards.directory(spaceID).appendingPathComponent("tasks.json"), initial: [])
    }

    func exportWorkspace() {
        guard canUseBoards, let space = currentSpace else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(Brand.name) Space.json"
        panel.allowedContentTypes = [.json]
        panel.message = "Includes web addresses, Canvas images, notes, Live Tabs, tasks, workflows and study data. Keep this file private. Local pages and videos become placeholders. Sign-ins stay on this Mac."
        guard panel.runModal() == .OK, let url = panel.url, space.id == spaceID, canUseBoards else { return }
        do {
            var parts = [snapshot()].compactMap { $0.spaces?.first { $0.spaceID == space.id } }
            if let app = NSApp.delegate as? AppController { parts += app.otherLayouts(in: spaceID, excluding: self) }
            var archive = SpaceTransfer(space: space, parts: parts)
            let canvas = SpaceBoards.canvas(spaceID), live = SpaceBoards.live(spaceID)
            let planner = SpaceBoards.planner(spaceID), workflows = SpaceBoards.workflows(spaceID)
            let tasks = checkList
            guard canvas.valid, live.valid, planner.valid, workflows.valid, tasks.valid else { throw CocoaError(.fileReadCorruptFile) }
            archive.cards = canvas.value.cards
            archive.viewport = canvas.value.viewport
            archive.live = live.value
            archive.planner = planner.value
            archive.tasks = tasks.value
            archive.workflows = workflows.value
            let decks = studyTools?.decks ?? StudyDeckStore(fileURL: StudyTools.decksURL)
            guard decks.problem == nil else { throw CocoaError(.fileReadCorruptFile) }
            archive.deck = decks.cards(in: spaceID)
            let directory = SpaceBoards.directory(spaceID)
            Task {
                do {
                    let data = try await Task.detached(priority: .userInitiated) { [archive] in
                        var output = archive
                        var left = SpaceTransfer.limit
                        for i in output.cards.indices {
                            switch output.cards[i].content {
                            case .image:
                                let id = output.cards[i].id
                                let jpg = directory.appendingPathComponent(id.uuidString + ".jpg")
                                let image = try Self.readLimited(jpg, limit: left)
                                left -= image.count
                                output.images[id] = image
                            case .movie: output.cards[i].content = .note("Local video · " + output.cards[i].title)
                            default: break
                            }
                        }
                        guard output.valid else { throw CocoaError(.fileWriteUnknown) }
                        let data = try JSONEncoder().encode(output)
                        guard data.count <= SpaceTransfer.limit else { throw CocoaError(.fileReadTooLarge) }
                        return data
                    }.value
                    guard canUseBoards, spaceID == space.id else { return }
                    try data.write(to: url, options: .atomic)
                    showPageToolNote("Space exported")
                } catch { showPageToolNote("Couldn’t export this Space. Check its files and the 100 MB limit.") }
            }
        } catch { showPageToolNote("Couldn’t read all the files for this Space.") }
    }

    nonisolated private static func readLimited(_ url: URL, limit: Int) throws -> Data {
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize, size <= limit else {
            throw CocoaError(.fileReadTooLarge)
        }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
        return data
    }

    func importWorkspace() {
        guard canUseBoards else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose an \(Brand.name) Space file. Import creates a new Space. Only open files you trust."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let copy = try await Task.detached(priority: .userInitiated) {
                    let data = try Self.readLimited(url, limit: SpaceTransfer.limit)
                    let archive = try JSONDecoder().decode(SpaceTransfer.self, from: data)
                    guard let copy = archive.freshCopy() else { throw CocoaError(.fileReadCorruptFile) }
                    return copy
                }.value
                guard canUseBoards else { return }
                let question = WispAlert("Import \(copy.space.name)?",
                    message: "\(copy.layout.tabs.count) tabs, \(copy.cards.count) Canvas cards and \(copy.live.count) Live Tabs. The selected page may load. Live Tabs start paused.",
                    actions: [.init("Cancel", role: .cancel), .init("Import", role: .primary)])
                guard await WispAlertCenter.run(question, in: hostWindow).action == 1, canUseBoards else { return }
                try installWorkspace(copy)
            } catch { showPageToolNote("Couldn’t import this Space. Check the format and the 100 MB limit.") }
        }
    }

    private func installWorkspace(_ copy: SpaceTransfer) throws {
        let id = copy.space.id
        let dir = SpaceBoards.directory(id)
        let decks = studyTools?.decks ?? StudyDeckStore(fileURL: StudyTools.decksURL)
        guard !spaces.contains(where: { $0.id == id }), !FileManager.default.fileExists(atPath: dir.path),
              copy.deck.isEmpty || decks.problem == nil else { throw CocoaError(.fileWriteUnknown) }
        let canvas = SpaceBoards.canvas(id)
        try canvas.makeDirectory()
        do {
            for (key, data) in copy.images { try data.write(to: canvas.imageURL(key), options: .atomic) }
            func put<T>(_ file: SpaceFile<T>, _ value: T) throws {
                file.value = value
                guard file.save() else { throw CocoaError(.fileWriteUnknown) }
            }
            try put(canvas, CanvasDocument(cards: copy.cards, viewport: copy.viewport))
            try put(SpaceBoards.live(id), copy.live)
            try put(SpaceBoards.planner(id), copy.planner)
            try put(SpaceBoards.workflows(id), copy.workflows)
            try put(SpaceBoards.file(dir.appendingPathComponent("tasks.json"), initial: [DailyCheck]()), copy.tasks)
        } catch { SpaceBoards.delete(id); throw error }
        if !copy.deck.isEmpty {
            decks.add(copy.deck, to: id)
            decks.flush()
        }
        settings.saveSpace(copy.space)
        let part = copy.layout
        let tabs = part.tabs.map { saved in
            let tab = BrowserTab(id: saved.id, url: saved.url, title: saved.title, isPinned: saved.isPinned)
            tab.mark = saved.mark
            tab.customTitle = saved.customTitle
            tab.customTitleIsAutomatic = saved.customTitleIsAutomatic == true
            tab.folderID = saved.folderID
            tab.openedAt = saved.openedAt ?? .now
            return tab
        }
        ensureStore(id).restore(tabs: tabs, selectedID: part.selectedTabID, recentOrder: part.recentOrder,
                                splits: part.splits ?? [], folders: part.folders ?? [])
        closeAppPage()
        switchSpace(to: id)
        sessionChanged()
        showPageToolNote("Space imported")
    }
}
