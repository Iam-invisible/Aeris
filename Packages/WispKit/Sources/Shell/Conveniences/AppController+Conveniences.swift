import BrowserCore
import Foundation

extension AppController {
    /// Keeps the everyday helpers' page scripts in step with their switches (and Notes, which highlights need).
    func observeConveniences() {
        let (helpers, notesOn) = withObservationTracking {
            (settings.settings.conveniences, settings.settings.isEnabled(.notes))
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeConveniences() }
        }
        Conveniences.shared.apply(helpers, notesOn: notesOn)
    }
}
