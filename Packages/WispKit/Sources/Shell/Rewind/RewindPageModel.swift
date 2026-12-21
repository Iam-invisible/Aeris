import BrowserCore
import Foundation
import Observation

/// The Rewind page's state: the timeline, the moment under the slider, and which of its tabs are open now. Lives as long
/// as the page is open.
@MainActor
@Observable
final class RewindPageModel {
    private(set) var marks: [RewindMark] = []
    private(set) var index = 0
    /// The moment under the slider. While the next one loads, the last one stays, so dragging never flickers.
    private(set) var moment: RewindMoment?
    private(set) var hasLoaded = false
    var isGoingBack = false
    /// The addresses of every tab open now.
    private(set) var openPages: Set<String> = []
    @ObservationIgnored private var loading: Task<Void, Never>?

    var mark: RewindMark? { marks.indices.contains(index) ? marks[index] : nil }
    /// The slider is at its right end: how things are now.
    var isAtNow: Bool { index == marks.count - 1 }

    func load(now: RewindMoment?) async {
        if let now { _ = await Rewind.shared.keepNow(now, ifNew: true) }
        refreshOpenPages(now)
        let selected = mark?.id
        let wasAtNow = isAtNow
        marks = await Rewind.shared.marks()
        index = wasAtNow ? max(marks.count - 1, 0) : marks.firstIndex { $0.id == selected } ?? max(marks.count - 1, 0)
        hasLoaded = true
        show()
    }

    func refreshOpenPages(_ now: RewindMoment?) {
        openPages = Set((now?.tabs ?? []).compactMap { $0.url.map(URLInputResolver.normalizedKey) })
    }

    func isOpen(_ tab: TabSnapshot) -> Bool { tab.url.map { openPages.contains(URLInputResolver.normalizedKey($0)) } ?? true }

    func select(_ index: Int) {
        let index = min(max(index, 0), max(marks.count - 1, 0))
        guard index != self.index else { return }
        self.index = index
        show()
    }

    private func show() {
        loading?.cancel()
        guard let id = mark?.id else { moment = nil; return }
        loading = Task {
            let loaded = await Rewind.shared.moment(id)
            guard !Task.isCancelled else { return }
            moment = loaded
        }
    }
}
