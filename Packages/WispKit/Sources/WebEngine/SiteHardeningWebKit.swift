import BrowserCore
import WebKit

/// Applies a site's `HardeningLevel` to a page load.
///
/// Why here: WebKit takes it per main-frame navigation (`WKWebpagePreferences`), puts the page in a process of
/// that level and gives its frames and popups the same. Set on every load, so a change reaches open tabs on
/// their next one.
public enum SiteHardeningWebKit {
    /// Whether this Mac has WebKit's hardened mode (macOS 26.4). Lockdown works from macOS 13, so always.
    public static var hasHardenedMode: Bool {
        if #available(macOS 26.4, *) { return true }
        return false
    }

    /// The levels this Mac offers, for pickers.
    public static var availableLevels: [HardeningLevel] {
        hasHardenedMode ? HardeningLevel.allCases : [.standard, .lockdown]
    }

    /// Whether the Mac itself is in Lockdown Mode, which already covers every site.
    @MainActor public static var isSystemLockdownOn: Bool {
        WKWebpagePreferences().isLockdownModeEnabled
    }

    /// Never loosens anything: `standard` leaves WebKit's defaults (and a Mac in Lockdown Mode stays locked down).
    @MainActor public static func apply(_ level: HardeningLevel, to preferences: WKWebpagePreferences) {
        switch level {
        case .standard:
            break
        case .hardened:
            if #available(macOS 26.4, *) {
                if preferences.securityRestrictionMode == .none {
                    preferences.securityRestrictionMode = .maximizeCompatibility
                }
            } else {
                // No hardened mode before macOS 26.4; Lockdown is the only stricter choice WebKit has there.
                preferences.isLockdownModeEnabled = true
            }
        case .lockdown:
            preferences.isLockdownModeEnabled = true
        }
    }
}
