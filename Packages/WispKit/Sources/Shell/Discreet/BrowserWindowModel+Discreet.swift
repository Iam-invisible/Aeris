import BrowserCore
import DesignSystem

/// The discreet card in a window. It shows whatever `sidePanel` is open, so everything that opens notes or the chat
/// (menus, shortcuts, "/") keeps working; only where they're drawn changes.
extension BrowserWindowModel {
    /// Notes or the chat, when they show as the card.
    var discreetPanel: SidePanel? {
        guard settings.settings.discreetCard.isOn, let panel = sidePanel, panel.canBeDiscreet else { return nil }
        return panel
    }

    /// What the panel beside the page shows.
    var dockedPanel: SidePanel? { discreetPanel == nil ? sidePanel : nil }

    /// The card's other side, if it can be had here.
    var otherDiscreetPanel: SidePanel? {
        let other: SidePanel = sidePanel == .notes ? .assistant : .notes
        return isEnabled(other.feature) && (!isPrivate || other == .assistant) ? other : nil
    }

    func setDiscreet(_ on: Bool) {
        withMotion(motion) { settings.update { $0.discreetCard.isOn = on } }
    }

    /// The keyboard goes back to the page when the card vanishes: nobody should type into something they can't see.
    func leaveDiscreetCard() {
        hostWindow?.makeFirstResponder(selectedController?.webView)
    }

    /// Discreet Chat and Discreet Notes: opens the card, or closes it when it's showing that already.
    func toggleDiscreet(_ panel: SidePanel) {
        if discreetPanel == panel { return closeSidePanel() }
        guard isEnabled(panel.feature), !isPrivate || panel == .assistant else { return }
        setDiscreet(true)
        if sidePanel != panel { toggleSidePanel(panel) }
    }
}

extension SidePanel {
    var canBeDiscreet: Bool { self == .notes || self == .assistant }
}
