import AppKit

/// Menu actions for the everyday helpers (View ▸ Cite This Page, Find Due Dates), hidden while their switch is off.
extension BrowserWindowController {
    @objc func citePage(_ sender: Any?) { model.citeSelectedPage() }
    @objc func findDueDates(_ sender: Any?) { model.findDueDatesOnSelectedPage() }

    func validateConvenienceItem(_ menuItem: NSMenuItem) -> Bool? {
        switch menuItem.action {
        case #selector(citePage(_:)):
            menuItem.isHidden = !model.helpers.citations
            return model.canCite
        case #selector(findDueDates(_:)):
            menuItem.isHidden = !model.helpers.dueDates
            return model.canFindDueDates
        default:
            return nil
        }
    }
}
