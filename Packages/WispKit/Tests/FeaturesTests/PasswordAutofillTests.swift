import AppKit
import Testing
import WebKit
@testable import Passwords

/// The autofill page script on real pages in a real web view (in an off-screen window, so focus works).
@MainActor
@Suite("Password autofill script")
struct PasswordAutofillTests {
    /// Collects what the script reports.
    final class Recorder {
        var events: [AutofillEvent] = []
        var urls: [URL] = []
        var focused: [AutofillEvent.Field] {
            events.compactMap { if case .focus(let field, _, _) = $0 { field } else { nil } }
        }
    }

    private func load(_ body: String, url: String = "https://accounts.example/login",
                      recorder: Recorder) async throws -> (WKWebView, NSWindow) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let controller = WKUserContentController()
        controller.addUserScript(PasswordAutofillScript.userScript())
        let handler = AutofillMessageHandler { event, _, url in
            recorder.events.append(event)
            recorder.urls.append(url)
            return true
        }
        controller.addScriptMessageHandler(handler, contentWorld: PasswordAutofillScript.world,
                                           name: PasswordAutofillScript.handlerName)
        configuration.userContentController = controller
        let window = NSWindow(contentRect: CGRect(x: -3000, y: -3000, width: 900, height: 700), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let webView = WKWebView(frame: window.contentLayoutRect, configuration: configuration)
        window.contentView = webView
        window.orderFrontRegardless()
        window.makeKey()
        window.makeFirstResponder(webView)
        webView.loadHTMLString("<html><body>\(body)</body></html>", baseURL: URL(string: url)!)
        for _ in 0..<200 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))
        return (webView, window)
    }

    private func settle() async throws { try await Task.sleep(for: .milliseconds(150)) }

    private func page(_ webView: WKWebView, _ script: String) async throws -> Any? {
        try await webView.evaluateJavaScript(script)
    }

    private let signIn = """
    <form id="f" onsubmit="event.preventDefault(); window.sent = true">
      <input id="q" type="search" placeholder="Search">
      <input id="u" type="email" name="email">
      <input id="p" type="password" name="password">
      <button>Sign in</button>
    </form>
    <script>
      window.inputs = [];
      document.addEventListener('input', (e) => window.inputs.push(e.target.id));
    </script>
    """

    @Test func reportsSignInFieldsAndFillsThemLikeTyping() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('u').focus()")
        try await settle()
        _ = try await page(webView, "document.getElementById('p').focus()")
        try await settle()
        #expect(recorder.focused == [.username, .password])
        #expect(recorder.urls.last == URL(string: "https://accounts.example/"))
        #expect(await PasswordAutofillScript.fill(username: "user@example.com", password: "correct horse", in: webView))
        #expect(try await page(webView, "document.getElementById('u').value") as? String == "user@example.com")
        #expect(try await page(webView, "document.getElementById('p').value") as? String == "correct horse")
        #expect(try await page(webView, "document.getElementById('q').value") as? String == "")
        // The page heard input events, as if the user typed (React and friends rely on them).
        #expect(try await page(webView, "window.inputs.join(',')") as? String == "u,p")
    }

    /// The fill focuses fields, and the window refocuses after Touch ID; neither may reopen the menu over the
    /// form. A user changing the value (or clicking the field) brings it back.
    @Test func filledFieldsDontReopenTheMenuOnFocus() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('u').focus()")
        try await settle()
        #expect(await PasswordAutofillScript.fill(username: "user@example.com", password: "correct horse", in: webView))
        try await settle()
        _ = try await page(webView, "document.getElementById('u').focus()")
        try await settle()
        _ = try await page(webView, "document.getElementById('p').focus()")
        try await settle()
        #expect(recorder.focused == [.username])
        _ = try await page(webView, "const u = document.getElementById('u'); u.value = 'other@example.com'; u.focus()")
        try await settle()
        #expect(recorder.focused == [.username, .username])
    }

    @Test func offersToSaveWhenTheFormIsSent() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, """
            document.getElementById('u').value = 'user@example.com';
            document.getElementById('p').value = 'hunter2hunter2';
            document.querySelector('button').click();
            """)
        try await settle()
        #expect(try await page(webView, "window.sent === true") as? Bool == true)
        #expect(recorder.events.contains(.submit(username: "user@example.com", password: "hunter2hunter2", isNew: false)))
        // Sending the same thing twice (click, then the form's submit event) reports it once.
        #expect(recorder.events.filter { if case .submit = $0 { true } else { false } }.count == 1)
    }

    @Test func signUpFormsGetANewPasswordInBothFields() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load("""
            <form onsubmit="event.preventDefault()">
              <input id="u" name="username">
              <input id="p1" type="password" autocomplete="new-password">
              <input id="p2" type="password" name="confirm">
              <button type="submit">Create account</button>
            </form>
            """, url: "https://shop.example/register", recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('p1').focus()")
        try await settle()
        #expect(recorder.focused == [.newPassword])
        #expect(await PasswordAutofillScript.fillNewPassword("abcdef-Ghijk2-mnopqr", in: webView))
        #expect(try await page(webView, "document.getElementById('p1').value + '|' + document.getElementById('p2').value") as? String
                == "abcdef-Ghijk2-mnopqr|abcdef-Ghijk2-mnopqr")
        _ = try await page(webView, "document.getElementById('u').value = 'newbie'; document.querySelector('button').click()")
        try await settle()
        #expect(recorder.events.contains(.submit(username: "newbie", password: "abcdef-Ghijk2-mnopqr", isNew: true)))
    }

    @Test func findsVerificationCodeFieldsAndUsernameFirstPages() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load("""
            <input id="code" autocomplete="one-time-code" inputmode="numeric" maxlength="6">
            <input id="other" name="nickname">
            """, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('code').focus()")
        try await settle()
        _ = try await page(webView, "document.getElementById('other').focus()")
        try await settle()
        #expect(recorder.focused == [.code])
        #expect(recorder.events.last == .blur)
        #expect(await PasswordAutofillScript.fillCode("123456", in: webView))
        #expect(try await page(webView, "document.getElementById('code').value") as? String == "123456")

        let lone = Recorder()
        let (webView2, window2) = try await load("""
            <form><input id="e" type="email" autocomplete="username"><button>Next</button></form>
            """, recorder: lone)
        defer { window2.close() }
        _ = try await page(webView2, "document.getElementById('e').focus()")
        try await settle()
        #expect(lone.focused == [.username])
    }

    /// A key press as the user makes it, through the window (so the page gets trusted events).
    private func press(_ characters: String, keyCode: UInt16, in window: NSWindow) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
                                               windowNumber: window.windowNumber, context: nil, characters: characters,
                                               charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)
            else { continue }
            window.sendEvent(event)
        }
    }

    private var typedUsernames: (Recorder) -> [String] {
        { $0.events.compactMap { if case .focus(.username, _, let typed) = $0 { typed } else { nil } } }
    }

    /// Typing in the username field keeps the suggestions going (the app narrows them) instead of closing
    /// them; the page's own scripted changes don't count.
    @Test func typingInTheUsernameFieldNarrowsTheSuggestions() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('u').focus()")
        try await settle()
        press("a", keyCode: 0, in: window)
        try await settle()
        press("n", keyCode: 45, in: window)
        try await settle()
        #expect(try await page(webView, "document.getElementById('u').value") as? String == "an")
        #expect(typedUsernames(recorder) == ["", "a", "an"])
        #expect(!recorder.events.contains(.blur))
        _ = try await page(webView, "const u = document.getElementById('u'); u.value = 'x'; u.dispatchEvent(new Event('input', { bubbles: true }))")
        try await settle()
        #expect(typedUsernames(recorder) == ["", "a", "an"])
    }

    /// With the menu open, Return only picks a row the arrow keys chose; otherwise it sends the form.
    @Test func returnSendsTheFormUnlessARowIsChosen() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        _ = try await page(webView, "document.getElementById('u').focus()")
        try await settle()
        press("\r", keyCode: 36, in: window)
        try await settle()
        #expect(try await page(webView, "window.sent === true") as? Bool == true)
        #expect(!recorder.events.contains(.key(.enter)))

        _ = try await page(webView, "window.sent = false; document.getElementById('p').focus()")
        try await settle()
        press(String(UnicodeScalar(NSDownArrowFunctionKey)!), keyCode: 125, in: window)
        try await settle()
        press("\r", keyCode: 36, in: window)
        try await settle()
        #expect(recorder.events.suffix(2) == [.key(.down), .key(.enter)])
        #expect(try await page(webView, "window.sent") as? Bool == false)
    }

    @Test func thePageCantSeeOrCallTheScript() async throws {
        let recorder = Recorder()
        let (webView, window) = try await load(signIn, recorder: recorder)
        defer { window.close() }
        // In the page's own world there's neither the fill API nor the message handler.
        #expect(try await page(webView, "typeof window.__wispPasswords") as? String == "undefined")
        #expect(try await page(webView, "!!(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.wispPasswords)") as? Bool == false)
    }

    @Test func malformedMessagesAreIgnored() {
        #expect(AutofillEvent(body: ["type": "focus", "field": "bogus", "rect": [:]]) == nil)
        #expect(AutofillEvent(body: ["type": "submit", "password": ""]) == nil)
        #expect(AutofillEvent(body: "hello") == nil)
        #expect(AutofillEvent(body: ["type": "key", "key": "down"]) == .key(.down))
    }
}
