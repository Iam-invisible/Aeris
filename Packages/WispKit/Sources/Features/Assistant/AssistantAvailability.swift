import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Whether Apple's on-device model can be used now. Only asked while the assistant is switched on, so
/// FoundationModels isn't touched otherwise. Wisp never uses Private Cloud Compute: everything stays on the Mac.
///
/// The answer is kept for a few seconds: asking the system takes about 2 ms, and Wisp asks on every title change
/// while a page loads (automatic tab names) and on every keystroke in the command bar. Whether the model is
/// ready changes over minutes (turning Apple Intelligence on, a download finishing), so a short wait is unseen.
public enum AssistantAvailability {
    @MainActor private static var cached: (status: AssistantStatus, at: Date)?

    @MainActor public static var status: AssistantStatus {
        if let cached, Date().timeIntervalSince(cached.at) < 5 { return cached.status }
        let status = currentStatus
        cached = (status, Date())
        return status
    }

    @MainActor private static var currentStatus: AssistantStatus {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { return .needsNewerMacOS }
        switch SystemLanguageModel.default.availability {
        case .available: return .available
        case .unavailable(.deviceNotEligible): return .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): return .appleIntelligenceOff
        case .unavailable(.modelNotReady): return .modelNotReady
        case .unavailable: return .unavailable
        }
        #else
        return .needsNewerMacOS
        #endif
    }
}
