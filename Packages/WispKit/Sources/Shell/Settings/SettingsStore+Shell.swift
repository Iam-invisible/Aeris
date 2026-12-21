import BrowserCore
import DesignSystem
import SwiftUI

extension SettingsStore {
    /// A SwiftUI binding to one setting; writing it saves the settings.
    func binding<Value>(_ keyPath: WritableKeyPath<BrowserSettings, Value>) -> Binding<Value> {
        Binding(get: { self.settings[keyPath: keyPath] },
                set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    /// Adds a new Space or saves changes to one, and returns it as saved. An empty name gets a suggested
    /// one; whether a Space keeps its own data is fixed when it's created, so later edits can't change it.
    @discardableResult
    func saveSpace(_ edited: Space) -> Space {
        var space = edited
        space.name = space.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if space.name.isEmpty { space.name = Space.suggestedName(existing: settings.spaces) }
        update { settings in
            if let index = settings.spaces.firstIndex(where: { $0.id == space.id }) {
                space.isolatesData = settings.spaces[index].isolatesData
                space.proxy = settings.spaces[index].proxy // set in Settings ▸ Privacy, not the editor
                settings.spaces[index] = space
            } else {
                settings.spaces.append(space)
            }
        }
        return space
    }
}
