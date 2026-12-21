import AppKit
import BrowserCore

/// View-menu actions for the study tools: Quiz Me, Review Cards, Explain Simply, Lecture Notes and study
/// sessions. Kept here so the controller itself only gains one line in `validateMenuItem`.
extension BrowserWindowController {
    @objc func quizMe(_ sender: Any?) { model.quizMe() }
    @objc func reviewCards(_ sender: Any?) { model.startReview() }
    @objc func explainSimply(_ sender: Any?) { model.explainSelection() }
    @objc func toggleLectureNotes(_ sender: Any?) { model.toggleLectureNotes() }

    @objc func toggleStudySession(_ sender: Any?) {
        guard let tools = model.powerTools?.study else { return }
        if tools.session == nil { tools.start() } else { tools.end() }
    }

    /// Validates the study items; nil for any other item.
    func validateStudyItem(_ menuItem: NSMenuItem) -> Bool? {
        let feature: BrowserFeature
        switch menuItem.action {
        case #selector(quizMe(_:)), #selector(reviewCards(_:)): feature = .quiz
        case #selector(explainSimply(_:)): feature = .explainSimply
        case #selector(toggleLectureNotes(_:)): feature = .lectureMode
        case #selector(toggleStudySession(_:)): feature = .studySessions
        default: return nil
        }
        let enabled = model.isEnabled(feature)
        menuItem.isHidden = !enabled
        guard enabled else { return false }
        let page = ["http", "https"].contains(model.selectedTab?.url?.scheme?.lowercased())
        switch menuItem.action {
        case #selector(quizMe(_:)):
            menuItem.isHidden = model.assistantMode(.quizzes) == .off
            return model.canQuiz && page
        case #selector(reviewCards(_:)):
            return !model.isPrivate
        case #selector(explainSimply(_:)):
            menuItem.isHidden = model.assistantMode(.explainSimply) == .off
            return model.canExplain && page
        case #selector(toggleLectureNotes(_:)):
            menuItem.title = model.sidePanel == .lecture ? "Hide Lecture Notes" : "Lecture Notes"
            return model.sidePanel == .lecture || model.canTakeLectureNotes
        default:
            menuItem.title = model.powerTools?.studyIfLoaded?.session == nil ? "Start Study Session" : "End Study Session"
            return true
        }
    }
}
