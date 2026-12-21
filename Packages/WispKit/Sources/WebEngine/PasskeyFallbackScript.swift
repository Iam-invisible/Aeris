import WebKit

/// Passkeys in a third-party browser need Apple's `com.apple.developer.web-browser.public-key-credential`
/// entitlement. Without it WebKit turns down every passkey request (`NotAllowedError`), and already says
/// no to `isUserVerifyingPlatformAuthenticatorAvailable()`, but `PublicKeyCredential.getClientCapabilities()`
/// still says passkeys, phones and passkey autofill all work. Sites that read it (more each year) then lead
/// with a passkey button that can only fail. This page script makes the answer match what WebKit will do, so
/// sites offer a password or code instead. Wisp installs it only while it doesn't have the entitlement.
public enum PasskeyFallbackScript {
    public static let scriptName = "wisp.passkeyFallback"

    @MainActor
    public static func userScript() -> WKUserScript {
        // The page's own world (sites read the value there), every frame (sign-in is often in an iframe),
        // before the page's scripts run.
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)
    }

    /// The capabilities WebKit can't deliver without the entitlement.
    static let unavailable = [
        "passkeyPlatformAuthenticator", "userVerifyingPlatformAuthenticator", "hybridTransport",
        "conditionalCreate", "conditionalGet", "conditionalMediation",
    ]

    static let source = """
    (() => {
      const PKC = window.PublicKeyCredential;
      if (!PKC || typeof PKC.getClientCapabilities !== 'function') return;
      const original = PKC.getClientCapabilities;
      const off = [\(unavailable.map { "'\($0)'" }.joined(separator: ", "))];
      const methods = {
        getClientCapabilities() {
          return original.call(PKC).then((caps) => {
            const out = Object.assign({}, caps);
            for (const key of off) out[key] = false;
            return out;
          });
        },
      };
      Object.defineProperty(PKC, 'getClientCapabilities', { value: methods.getClientCapabilities, writable: true, configurable: true });
    })();
    """
}
