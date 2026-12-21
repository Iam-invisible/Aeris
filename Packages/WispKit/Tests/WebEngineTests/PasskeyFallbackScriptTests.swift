import Testing
import WebKit
@testable import WebEngine

/// Without Apple's passkey entitlement WebKit refuses passkeys but its capabilities say they work; the
/// fallback script makes them agree, so sites offer a password instead.
@MainActor
@Suite("Passkey fallback script")
struct PasskeyFallbackScriptTests {
    private func capabilities(withScript: Bool) async throws -> [String: Bool] {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        if withScript { configuration.userContentController.addUserScript(PasskeyFallbackScript.userScript()) }
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.loadHTMLString("<html><body><iframe srcdoc='x'></iframe></body></html>",
                               baseURL: URL(string: "https://site.example/")!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        let value = try await webView.callAsyncJavaScript(
            "return JSON.stringify(await PublicKeyCredential.getClientCapabilities())",
            arguments: [:], in: nil, contentWorld: .page) as? String ?? "{}"
        return try JSONDecoder().decode([String: Bool].self, from: Data(value.utf8))
    }

    @Test func passkeysReadAsUnavailableAndTheRestIsKept() async throws {
        let plain = try await capabilities(withScript: false)
        let patched = try await capabilities(withScript: true)
        #expect(PasskeyFallbackScript.unavailable.contains { plain[$0] == true }, "WebKit no longer claims passkeys")
        for key in PasskeyFallbackScript.unavailable where plain[key] != nil {
            #expect(patched[key] == false, "\(key)")
        }
        // Everything else is WebKit's own answer.
        for (key, value) in plain where !PasskeyFallbackScript.unavailable.contains(key) {
            #expect(patched[key] == value, "\(key)")
        }
        #expect(patched.keys.sorted() == plain.keys.sorted())
    }
}
