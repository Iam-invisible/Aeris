import Foundation
import LocalAuthentication

/// Asks the person at the Mac to prove it's them (Touch ID, an Apple Watch, or the Mac's password) before a
/// password is filled, shown or exported. This guards against someone using an unlocked Mac; the vault's
/// encryption is what guards the file (see DECISIONS.md "Passwords").
@MainActor
public enum OwnerCheck {
    /// For tests and previews: skip the prompt and answer this instead.
    public static var answerForTesting: Bool?

    /// `reason` finishes the sentence "Wisp is trying to …", for example "fill your password for github.com".
    public static func confirm(_ reason: String) async -> Bool {
        if let answerForTesting { return answerForTesting }
        let context = LAContext()
        context.localizedFallbackTitle = "Use Password…"
        var error: NSError?
        // Without Touch ID or a Watch this still works: macOS asks for the login password.
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return false }
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
