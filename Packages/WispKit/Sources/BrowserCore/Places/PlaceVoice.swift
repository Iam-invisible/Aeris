import Foundation

/// The words Wisp uses in each place: the start page's line, empty states and hint sign-offs.
///
/// Why: a place should sound like itself, not just look like it. Study is a study buddy, Dev is terse,
/// Everyday is easygoing. Kept in one pure type so the copy is easy to review and test, and the views stay dumb.
public enum PlaceVoice {
    /// The start page's heading. Study and Everyday lead with the day; Dev gets straight to work.
    public static func heading(for place: SpacePlace, date: Date, calendar: Calendar = .current) -> String {
        switch place {
        case .dev: "Back to building."
        case .study, .everyday:
            date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
        }
    }

    /// The friendly line under the heading, built from what's waiting today.
    public static func line(for place: SpacePlace, hour: Int, cardsDue: Int, lecture: String?,
                            studyingMinutesLeft: Int? = nil) -> String {
        let greeting = StartGreeting.text(hour: hour)
        switch place {
        case .study:
            if let minutes = studyingMinutesLeft { return "Studying. \(minutes) min to go, you've got this." }
            var parts: [String] = []
            if cardsDue > 0 { parts.append("\(cardsDue) \(cardsDue == 1 ? "card" : "cards") due") }
            if let lecture { parts.append("\(lecture) waiting") }
            if parts.isEmpty { return "\(greeting)! Nothing due. Fresh page." }
            return "\(greeting)! " + parts.joined(separator: " & ") + "."
        case .dev:
            return "Your local servers, repos and docs are below."
        case .everyday:
            return greeting
        }
    }

    /// What an empty Space says.
    public static func emptySpace(for place: SpacePlace) -> String {
        switch place {
        case .study: "Nothing open. Fresh page."
        case .dev: "No tabs. Clean slate."
        case .everyday: "All calm. Nothing open."
        }
    }

    /// The study-session end line.
    public static func sessionDone(minutes: Int) -> String {
        "Session done. \(minutes) minutes in the books."
    }
}
