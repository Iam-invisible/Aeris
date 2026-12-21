import BrowserCore
import DesignSystem
import Foundation

extension BrowserWindowModel {
    var canRewind: Bool { !isPrivate && Rewind.shared.isOn }

    func showRewind() {
        guard canRewind else { return }
        showAppPage(.rewind)
    }

    /// Takes every window back to a moment. How things are now is kept first, so you can always return.
    func rewind(to id: Int64, actions: RewindActions, offersReturn: Bool = true) async {
        // Without a way back there's no going back.
        guard let now = actions.now(), let moment = await Rewind.shared.moment(id, withStates: true) else {
            return showPageToolNote("Couldn't open that moment")
        }
        let present = await Rewind.shared.keepNow(now)
        guard present != nil || now.tabs.isEmpty else { return showPageToolNote("Couldn't save your tabs, so nothing changed") }
        guard await actions.goBack(moment, self) else { return }
        let state = conveniences
        let offer = offersReturn ? present.map { RewindReturn(present: $0, then: moment.date) } : nil
        withMotion(motion) { state.rewindReturn = offer }
        guard let offer else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard let self, self.conveniencesIfMade?.rewindReturn == offer else { return }
            self.dismissRewindReturn()
        }
    }

    func returnFromRewind() {
        guard let offer = conveniencesIfMade?.rewindReturn, let actions = appPageServices?.rewind() else { return }
        dismissRewindReturn()
        Task { await rewind(to: offer.present, actions: actions, offersReturn: false) }
    }

    func dismissRewindReturn() {
        withMotion(motion) { conveniencesIfMade?.rewindReturn = nil }
    }
}
