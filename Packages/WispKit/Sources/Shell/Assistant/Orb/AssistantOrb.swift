import Assistant
import BrowserCore
import DesignSystem
import Foundation
import Observation
import SwiftUI

/// The assistant's orb in one window: takes a question, thinks while the chat works on it, then splits off the answer.
///
/// The words and plans themselves are the window's `AssistantChat`, the same one the side panel shows, so a chat
/// started here carries on there. This only times the steps between them.
///
/// Trap: change `state` first, and anything else in the same animation or after it. Changing something else just
/// before an animated change makes SwiftUI draw in the middle of that change; a view then reads the old state and
/// isn't told about the new one. (Clearing the draft first left the empty field out until the answer came, about one
/// question in five.)
@MainActor
@Observable
final class AssistantOrb {
    private(set) var state = OrbState()
    /// What's typed in the field. Kept when the field closes, so a stray click doesn't lose it.
    var draft = ""
    /// The answer just formed, so its words breeze in.
    private(set) var isFresh = false
    /// Bumped to poke the jelly.
    private(set) var nudges = 0

    @ObservationIgnored private var steps: Task<Void, Never>?

    /// It sets off and is seen working for at least this long, even when the answer is instant ("remember that …").
    private static let shortestWork: Duration = .milliseconds(900)

    func nudge() { nudges += 1 }

    func openField(_ motion: MotionPreset) { withExpressiveMotion(motion) { state.openField() } }

    func closeField(_ motion: MotionPreset) { withMotion(motion) { state.closeField() } }

    /// Works on something. `ask` hands it to the chat, or returns false when there's nothing to do after all. The
    /// answer forms only if there is one and `showsAnswer` (the side panel isn't already showing it).
    func work(on chat: AssistantChat, motion: MotionPreset, showsAnswer: @escaping @MainActor () -> Bool,
              ask: @escaping @MainActor () async -> Bool) {
        steps?.cancel()
        withMotion(motion) {
            state.startWork()
            isFresh = false
        }
        steps = Task {
            let began = ContinuousClock.now
            var asked = await ask()
            // Watching for the end by looking ten times a second: only while it works, and a stopped or replaced
            // chat can't leave it waiting.
            while asked, chat.isResponding, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
            if asked, motion.allowsAmbientMotion { try? await Task.sleep(until: began + Self.shortestWork) }
            guard !Task.isCancelled else { return }
            asked = asked && showsAnswer() && !Self.answer(in: chat).isEmpty
            state.finishWork(withAnswer: asked)
            guard asked else { return }
            if motion.allowsAmbientMotion {
                try? await Task.sleep(for: .seconds(OrbBody.divideDuration / WispOrb.speed(motion)))
            }
            guard !Task.isCancelled else { return }
            withExpressiveMotion(motion) {
                state.formAnswer()
                isFresh = true
            }
            AccessibilityNotification.Announcement("The assistant answered").post()
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withMotion(motion) { isFresh = false }
        }
    }

    /// Stops the work; nothing splits off.
    func stop(_ chat: AssistantChat) {
        steps?.cancel()
        chat.stop()
        state.finishWork(withAnswer: false)
    }

    /// The answer goes back into the orb.
    func dismissAnswer(_ motion: MotionPreset) {
        guard state.hasAnswer else { return closeField(motion) }
        steps?.cancel()
        withMotion(motion) {
            state.dismissAnswer()
            isFresh = false
        }
        steps = Task {
            if motion.allowsAmbientMotion {
                try? await Task.sleep(for: .seconds(OrbBody.absorbDuration / WispOrb.speed(motion)))
            }
            guard !Task.isCancelled else { return }
            state.absorbed()
        }
    }

    /// Everything back in (the assistant was turned off, or the chat moved to the side panel).
    func reset() {
        steps?.cancel()
        state.reset()
        isFresh = false
    }

    /// What came back since the last question: the answer, a note, or a plan. An answer still without words isn't one.
    static func answer(in chat: AssistantChat) -> [AssistantChat.Message] {
        let question = chat.messages.lastIndex { $0.role == .user }
        let since = question.map { chat.messages[($0 + 1)...] } ?? chat.messages[...]
        return since.filter { $0.role == .plan || !$0.text.isEmpty }
    }
}
