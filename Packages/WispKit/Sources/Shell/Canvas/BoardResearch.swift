import BrowserCore
import Foundation
import WebKit

/// Each canvas window has its own set of running previews. Looking one up never starts or retains a web view.
@MainActor
final class CanvasReaders {
    let views = NSMapTable<NSUUID, WKWebView>.strongToWeakObjects()

    func sources(_ cards: [CanvasCard], model: BrowserWindowModel) -> [ResearchRequest.Source] {
        cards.compactMap { card in
            switch card.content {
            case .note(let value):
                let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                return .init(id: card.id, title: String(text.prefix(64)), url: nil, text: text)
            case .website(let url):
                guard !model.isProtected(url), model.boardAllows(url), let web = views.object(forKey: card.id as NSUUID),
                      let current = web.url, !model.isProtected(current), model.boardAllows(current) else { return nil }
                return .init(id: card.id, title: web.title ?? card.title, url: current, web: web)
            default: return nil
            }
        }
    }
}

extension BrowserWindowModel {
    func researchLiveTabs(_ pins: [LiveTab]) {
        guard canUseBoards, assistantMode(.compareTabs) != .off else { return }
        let sources = pins.compactMap { pin -> ResearchRequest.Source? in
            let reading = pin.reading
            guard !isProtected(reading.url), boardAllows(reading.url), !reading.lastValue.isEmpty else { return nil }
            let status = pin.paused ? "Paused" : reading.failures > 0 ? "Last successful reading" : "Checked"
            let date = reading.lastChecked.formatted(date: .abbreviated, time: .shortened)
            return .init(id: pin.id, title: "\(reading.title) · \(reading.lastValue.prefix(56))",
                         url: reading.url, text: "\(status) · \(date)\n\(reading.lastValue)")
        }
        research = ResearchRequest(space: spaceID, title: "Ask Live Tabs", sources: sources, picked: [],
                                   question: "Summarize these readings and flag any paused or outdated ones.")
    }
}
