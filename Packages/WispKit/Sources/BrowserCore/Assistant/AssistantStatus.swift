import Foundation

/// Whether the on-device model can be used, and what to tell the user if not.
/// The app maps the system's availability answer onto this, so the wording lives in one tested place.
public enum AssistantStatus: Equatable, Sendable {
    case available, needsNewerMacOS, deviceNotEligible, appleIntelligenceOff, modelNotReady, unavailable

    public var isAvailable: Bool { self == .available }

    /// nil when available; otherwise one friendly sentence explaining what to do.
    public var message: String? {
        switch self {
        case .available: nil
        case .needsNewerMacOS: "The assistant needs macOS 26 or later."
        case .deviceNotEligible: "This Mac can't run Apple Intelligence."
        case .appleIntelligenceOff: "Turn on Apple Intelligence in System Settings to use the assistant."
        case .modelNotReady: "Apple Intelligence is still getting ready. Try again in a few minutes."
        case .unavailable: "The assistant isn't available right now."
        }
    }
}
