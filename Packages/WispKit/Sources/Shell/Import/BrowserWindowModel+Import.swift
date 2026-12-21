import BrowserCore
import Foundation
import Import

extension BrowserWindowModel {
    /// Adds tabs brought over from another browser to a Space, after the tabs already there. Pinned tabs join
    /// the pinned section. Nothing loads until a tab is selected, so importing 200 tabs costs almost nothing.
    func addImportedTabs(_ tabs: [ImportedTab], toSpace spaceID: UUID) {
        guard !isPrivate, !tabs.isEmpty else { return }
        let target = ensureStore(spaceID)
        for imported in tabs {
            let tab = BrowserTab(url: imported.url, title: imported.title, isPinned: imported.isPinned)
            if imported.isPinned {
                let index = target.tabs.firstIndex { !$0.isPinned } ?? target.tabs.count
                target.insert(tab, at: index, select: false)
            } else {
                target.add(tab, placement: .end, select: false)
            }
        }
        sessionChanged()
    }
}
