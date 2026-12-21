import Foundation
import Security

/// Whether this copy of Wisp may use passkeys. Apple grants third-party browsers the
/// `com.apple.developer.web-browser.public-key-credential` entitlement on request, and it only takes effect in
/// a build signed with a provisioning profile that carries it. Until then WebKit turns every passkey request
/// down, so Wisp tells sites passkeys aren't available (`PasskeyFallbackScript`) and they offer passwords.
enum PasskeySupport {
    static let entitlement = "com.apple.developer.web-browser.public-key-credential"

    /// Read from the running app's own signature, so a build with the entitlement turns passkeys on by itself.
    static let isAvailable: Bool = {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, entitlement as CFString, nil) else { return false }
        return (value as? Bool) == true
    }()
}
