import SwiftUI

public extension View {
    /// Makes everything under a window's root draw as Wisp's: `Toggle`s as Wisp switches, `ProgressView`s as Wisp
    /// bars and wind lines, `Form`s as Wisp's section cards, `LabeledContent` and `DisclosureGroup` rows in Wisp's
    /// layout, Wisp's focus ring in place of macOS's blue one; and it hosts the window's Wisp sheets, alerts, menus,
    /// pop-ups and tooltips. Put it once on each window's root view.
    func wispControls() -> some View {
        self
            .toggleStyle(.wisp)
            .progressViewStyle(.wisp)
            .formStyle(.wisp)
            .labeledContentStyle(.wisp)
            .disclosureGroupStyle(.wisp)
            .focusEffectDisabled()
            .modifier(WispAlertHost())
            .modifier(WispSheetHost())
            .modifier(WispMenuHost())
            .modifier(WispPopoverHost())
            .modifier(WispTooltipHost())
    }
}
