import BrowserCore
import DesignSystem
import Foundation
import Observation

/// Rewind's timeline for the whole app: turns session saves into moments (`RewindRecorder`) and keeps them in
/// `Rewind.sqlite`.
///
/// Costs no extra work on the main thread: it uses the snapshot the session save already took, and the file is opened
/// and written on its own actor. Off, it holds nothing and the file is empty.
@MainActor
@Observable
final class Rewind {
    static let shared = Rewind()

    private static var fileURL: URL { Brand.applicationSupportURL.appendingPathComponent("Rewind.sqlite") }
    private(set) var isOn = false
    /// Bumped when moments were forgotten, so an open Rewind page reloads.
    private(set) var revision = 0
    @ObservationIgnored private var keep: RewindKeep = .month
    @ObservationIgnored private var recorder = RewindRecorder()
    @ObservationIgnored private var opened: RewindDatabase?
    /// The last write, so they happen in order and quitting can wait for them.
    @ObservationIgnored private var tail: Task<Void, Never>?

    private var database: RewindDatabase? {
        if opened == nil, isOn { opened = try? RewindDatabase(url: Self.fileURL) }
        return opened
    }

    func apply(_ on: Bool, keep: RewindKeep) {
        let shorter = isOn && keep.interval < self.keep.interval
        self.keep = keep
        if on != isOn {
            let database = on ? nil : database // still on here, so a file from an earlier run opens too
            isOn = on
            if !on { deleteEverything(in: database) }
        } else if shorter {
            change { try await $0.thin(now: .now, keep: keep) }
        }
    }

    private func deleteEverything(in database: RewindDatabase?) {
        recorder.forget()
        let previous = tail
        tail = Task.detached(priority: .utility) {
            await previous?.value
            try? await database?.removeAll()
        }
        let emptied = tail
        Task {
            await emptied?.value
            if !isOn { opened = nil }
            revision += 1
        }
    }

    // MARK: Keeping

    func sessionSaved(_ windows: [WindowSnapshot], spaces: [Space]) {
        guard isOn else { return }
        for moment in recorder.sessionChanged(to: RewindMoment(date: .now, windows: windows, spaces: spaces)) { add(moment) }
    }

    private func add(_ moment: RewindMoment) {
        let keep = keep
        write { try await $0.add(moment, keep: keep) }
    }

    /// Keeps how things are right now without waiting for the next save, and returns its place on the timeline.
    /// - Parameter ifNew: only when the timeline doesn't end with these tabs already.
    func keepNow(_ moment: RewindMoment, ifNew: Bool = false) async -> Int64? {
        guard isOn, let database, !moment.tabs.isEmpty, !(ifNew && recorder.endsWith(moment)) else { return nil }
        if let waiting = recorder.flush(), waiting.tabs != moment.tabs { add(waiting) }
        recorder.kept(moment)
        await tail?.value
        return try? await database.add(moment, keep: keep)
    }

    /// Wisp is quitting: what's waiting is kept, and the file gets a moment to finish.
    func finish() {
        guard isOn else { return }
        if let waiting = recorder.flush() { add(waiting) }
        guard let tail else { return }
        let done = DispatchSemaphore(value: 0)
        Task.detached { await tail.value; done.signal() }
        _ = done.wait(timeout: .now() + 2)
    }

    private func write(_ work: @escaping @Sendable (RewindDatabase) async throws -> Void) {
        guard let database else { return }
        let previous = tail
        tail = Task.detached(priority: .utility) {
            await previous?.value
            try? await work(database)
        }
    }

    /// A write that takes moments away.
    private func change(_ work: @escaping @Sendable (RewindDatabase) async throws -> Void) {
        guard isOn else { return }
        write(work)
        let written = tail
        Task {
            await written?.value
            revision += 1
        }
    }

    // MARK: Looking

    func marks() async -> [RewindMark] {
        await tail?.value
        return (try? await database?.marks()) ?? []
    }

    func moment(_ id: Int64, withStates: Bool = false) async -> RewindMoment? {
        try? await database?.moment(id, withStates: withStates)
    }

    // MARK: Forgetting

    /// History was cleared from `date` on (nil: all of it).
    func forget(since date: Date?) {
        recorder.forget()
        change { if let date { try await $0.forget(since: date) } else { try await $0.removeAll() } }
    }

    func forget(addresses: Set<String>) {
        guard !addresses.isEmpty else { return }
        recorder.forget()
        change { try await $0.forget(addresses: addresses) }
    }

    func forget(sites: [String]) {
        guard !sites.isEmpty else { return }
        recorder.forget()
        change { try await $0.forget(sites: sites) }
    }
}

/// What the Rewind page can do to the app's windows (from `AppController`).
@MainActor
struct RewindActions {
    /// How every regular window is right now.
    let now: () -> RewindMoment?
    /// Takes every window back. False when you decided against it.
    let goBack: (RewindMoment, BrowserWindowModel) async -> Bool
    /// Opens the moment in new windows and leaves the ones you have alone.
    let openBeside: (RewindMoment) -> Void
}

/// The way back from a rewind.
struct RewindReturn: Equatable {
    /// The moment kept just before going back.
    let present: Int64
    /// The time you went back to.
    let then: Date
}

enum RewindWording {
    /// "Tue, Dec 9 at 4:02 PM".
    static let moment = Date.FormatStyle(date: .omitted, time: .shortened).weekday(.abbreviated).month(.abbreviated).day()
}
