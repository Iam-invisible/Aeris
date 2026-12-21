import Foundation

/// How setup's "What are you using Wisp for?" picks change the Spaces.
///
/// Why: plain rules, kept out of the view so they're tested. The first pick turns your first Space into that
/// place (so a student lands on lined paper straight away); a second pick gets a Space of its own. Unticking
/// puts your first Space back to Everyday, and removes only Spaces setup itself added.
public enum PlaceSetup {
    /// - Parameter added: Spaces this setup added; updated with any it adds or removes.
    public static func spaces(_ spaces: [Space], setting place: SpacePlace, on: Bool, added: inout Set<UUID>) -> [Space] {
        guard place != .everyday else { return spaces }
        var spaces = spaces
        if on {
            guard !spaces.contains(where: { $0.place == place }) else { return spaces }
            if let first = spaces.indices.first, !spaces.contains(where: { $0.place != .everyday }) {
                spaces[first].place = place
                if [SpacePlace.everyday.defaultIcon, "wisp.spark"].contains(spaces[first].icon) {
                    spaces[first].icon = place.defaultIcon
                }
            } else {
                let space = Space(name: place == .study ? "School" : "Projects", icon: place.defaultIcon,
                                  color: .breeze, place: place)
                added.insert(space.id)
                spaces.append(space)
            }
        } else {
            spaces = spaces.compactMap { space in
                guard space.place == place else { return space }
                if added.contains(space.id) {
                    added.remove(space.id)
                    return nil
                }
                var kept = space
                kept.place = .everyday
                if kept.icon == place.defaultIcon { kept.icon = SpacePlace.everyday.defaultIcon }
                return kept
            }
        }
        return spaces
    }
}
