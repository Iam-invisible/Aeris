import Assistant
import BrowserCore
import Foundation
import WebKit

/// Capture identities when the chooser opens. A navigation or a stopped preview must never substitute new content.
@MainActor
struct ResearchRequest: Identifiable {
    @MainActor struct Source: Identifiable {
        let id: UUID
        let title: String
        let url: URL?
        weak var web: WKWebView?
        var text: String? = nil

        var ready: Bool {
            if let text { return !text.isEmpty }
            guard let web, web.url == url, !web.isLoading else { return false }
            return true
        }

        func read() async -> PageText? {
            guard ready else { return nil }
            if let text { return PageText(title: title, url: url, text: text) }
            guard let web, let page = await PageReader.read(web), page.url == url, ready else { return nil }
            return PageText(title: title, url: url, text: page.text)
        }
    }

    let id = UUID()
    let space: UUID
    let title: String
    let sources: [Source]
    let picked: [UUID]
    var question = ""
    var tabs = false
    var editingWorkflows = false
    var saveToCanvas: ((String) -> Void)?

    func available(in model: BrowserWindowModel) -> Bool {
        model.spaceID == space && !model.isLockedOut && model.panicCover == nil &&
            model.assistantMode(.compareTabs) != .off && (tabs || model.canUseBoards)
    }

    func current(_ source: Source, in model: BrowserWindowModel) -> Bool {
        guard available(in: model), !model.isProtected(source.url), source.ready else { return false }
        if tabs {
            return model.store.tab(source.id)?.url == source.url && model.liveWebView(for: source.id) === source.web
        }
        return source.url.map(model.boardAllows) ?? true
    }
}

extension BrowserWindowModel {
    func researchTabs(_ question: String = "", selecting ids: [UUID]? = nil) {
        guard assistantMode(.compareTabs) != .off, !isLockedOut, panicCover == nil else { return }
        dismissCommandBar()
        showsCompareTabs = false
        let sources = compareCandidates.map {
            ResearchRequest.Source(id: $0.id, title: $0.displayTitle, url: $0.url, web: liveWebView(for: $0.id))
        }
        var selection = ids ?? store.multiSelectedIDs
        if selection.isEmpty, let split = store.selectedSplit { selection = [split.left, split.right] }
        if selection.isEmpty, let id = selectedTab?.id { selection = [id] }
        let ready = Set(sources.filter(\.ready).map(\.id))
        let picked = selection.filter { ready.contains($0) }
        research = ResearchRequest(space: spaceID, title: "Ask across tabs", sources: sources,
                                   picked: picked.count > ResearchBrief.limit ? [] : picked, question: question, tabs: true)
    }
}
