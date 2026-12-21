import AppKit
import BrowserCore
import Observation

/// Separate files keep a sidebar refresh independent of canvas size. Windows in a Space share edits.
@MainActor
enum SpaceBoards {
    static let pinned = Notification.Name("WispLiveTabPinned")

    private static let root = Brand.applicationSupportURL.appendingPathComponent("Boards", isDirectory: true)

    static func directory(_ id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    static func delete(_ id: UUID) {
        let directory = directory(id)
        discard(directory.appendingPathComponent("student.json"))
        discard(directory.appendingPathComponent("tasks.json"))
        discard(directory.appendingPathComponent("workflows.json"))
        discard(directory.appendingPathComponent("live.json"))
        discard(directory.appendingPathComponent("canvas.json"))
        if FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    static func workflows(_ id: UUID) -> SpaceFile<[ResearchWorkflow]> {
        SpaceFile.shared(directory(id), name: "workflows", initial: [])
    }

    static func live(_ id: UUID) -> SpaceFile<[LiveTab]> {
        SpaceFile.shared(directory(id), name: "live", initial: [])
    }

    static func canvas(_ id: UUID) -> SpaceFile<CanvasDocument> {
        SpaceFile.shared(directory(id), name: "canvas", initial: CanvasDocument())
    }

    private static let files = NSMapTable<NSURL, AnyObject>.strongToWeakObjects()
    static func file<Value: Codable>(_ url: URL, initial: Value) -> SpaceFile<Value> {
        if let store = files.object(forKey: url as NSURL) as? SpaceFile<Value> { return store }
        let store = SpaceFile(url, initial: initial)
        files.setObject(store, forKey: url as NSURL)
        return store
    }

    static func discard(_ url: URL) {
        (files.object(forKey: url as NSURL) as? any BoardFile)?.invalidate()
        files.removeObject(forKey: url as NSURL)
    }
}

@MainActor private protocol BoardFile: AnyObject {
    func invalidate()
}

struct CanvasDocument: Codable {
    var cards: [CanvasCard] = []
    var viewport = CanvasViewport()
}

/// Writes small manifests atomically. A damaged or newer file must never be overwritten with an empty board.
@MainActor @Observable
final class SpaceFile<Value: Codable>: BoardFile {
    let url: URL
    var value: Value
    private(set) var error: String?
    private(set) var valid = true
    var checking: UUID?
    @ObservationIgnored private var pending: Task<Void, Never>?

    fileprivate static func shared(_ directory: URL, name: String, initial: Value) -> SpaceFile<Value> {
        SpaceBoards.file(directory.appendingPathComponent(name + ".json"), initial: initial)
    }

    init(_ url: URL, initial: Value) {
        self.url = url
        value = initial
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do { value = try JSONDecoder().decode(Value.self, from: Data(contentsOf: url)) }
        catch {
            valid = false
            self.error = "Couldn’t read \(url.lastPathComponent). Your file is unchanged."
        }
    }

    func invalidate() {
        valid = false
        pending?.cancel()
    }

    func imageURL(_ id: UUID) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(id.uuidString + ".jpg")
    }

    func makeDirectory() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    func saveSoon() {
        pending?.cancel()
        pending = Task {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            save()
        }
    }

    @discardableResult func save() -> Bool {
        pending?.cancel()
        pending = nil
        guard valid else { return false }
        do {
            try makeDirectory()
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
            error = nil
            return true
        } catch {
            self.error = "Couldn’t save changes. Check available disk space."
            return false
        }
    }
}
