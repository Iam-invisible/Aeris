import WebKit

/// The page side of password autofill. It runs in its own content world, so the page can neither see it nor
/// call it: it finds sign-in, sign-up and verification-code fields, tells the app when one is focused (with
/// where it is, for the suggestions menu) and when a form is sent (to offer saving), and fills fields only
/// when the app asks. It never reads saved passwords; the app hands over one login at a time.
public enum PasswordAutofillScript {
    public static let scriptName = "wisp.passwords"
    public static let handlerName = "wispPasswords"

    @MainActor public static var world: WKContentWorld { .world(name: "wisp.passwords") }

    @MainActor
    public static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: world)
    }

    /// Fills the focused form: `username` and/or `password` (nil leaves a field alone).
    @MainActor
    public static func fill(username: String?, password: String?, in webView: WKWebView) async -> Bool {
        await run("return api ? api.fill(username, password) : false",
                  ["username": username ?? NSNull(), "password": password ?? NSNull()], in: webView)
    }

    /// Puts a new password in the sign-up or change-password form's new-password fields (and its confirmation).
    @MainActor
    public static func fillNewPassword(_ password: String, in webView: WKWebView) async -> Bool {
        await run("return api ? api.fillNew(password) : false", ["password": password], in: webView)
    }

    /// Types a verification code into the focused code field (or the page's code field).
    @MainActor
    public static func fillCode(_ code: String, in webView: WKWebView) async -> Bool {
        await run("return api ? api.fillCode(code) : false", ["code": code], in: webView)
    }

    /// Tells the script the suggestions menu closed, so arrow keys and Return go back to the page.
    @MainActor
    public static func menuClosed(in webView: WKWebView) {
        Task { _ = await run("if (api) api.menuClosed(); return true", [:], in: webView) }
    }

    @MainActor
    private static func run(_ body: String, _ arguments: [String: Any], in webView: WKWebView) async -> Bool {
        let script = "const api = window.__wispPasswords; " + body
        let value = try? await webView.callAsyncJavaScript(script, arguments: arguments, in: nil, contentWorld: world)
        return (value as? Bool) ?? false
    }

    static let source = #"""
    (() => {
      const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.wispPasswords;
      if (!handler || window.__wispPasswords) return;

      const visible = (el) => {
        if (!el || !el.isConnected || el.disabled || el.readOnly) return false;
        const r = el.getBoundingClientRect();
        if (r.width < 2 || r.height < 2) return false;
        const s = getComputedStyle(el);
        return s.visibility !== 'hidden' && s.display !== 'none' && Number(s.opacity) > 0.05;
      };
      const attrs = (el) => [el.name, el.id, el.getAttribute('autocomplete'), el.getAttribute('placeholder'),
                             el.getAttribute('aria-label')].join(' ').toLowerCase();
      const ac = (el) => (el.getAttribute('autocomplete') || '').toLowerCase();
      const textTypes = new Set(['text', 'email', 'tel', '']);
      const isTextInput = (el) => el instanceof HTMLInputElement && textTypes.has((el.getAttribute('type') || '').toLowerCase());
      const scope = (el) => el.form || el.closest('form') || document;
      const passwordsIn = (root) => [...root.querySelectorAll('input[type=password]')].filter(visible);

      const codeWords = /(one.?time|otp|totp|2fa|mfa|two.?factor|verification|verify|security.?code|auth(entication)?.?code|passcode|token)/;
      const isCodeField = (el) => {
        if (!(el instanceof HTMLInputElement) || !visible(el)) return false;
        if (ac(el).includes('one-time-code')) return true;
        if (!isTextInput(el) && (el.getAttribute('type') || '').toLowerCase() !== 'number') return false;
        const max = Number(el.getAttribute('maxlength') || 0);
        return codeWords.test(attrs(el)) && (max === 0 || (max >= 6 && max <= 10));
      };
      const isNewPassword = (field) => {
        const a = ac(field);
        if (a.includes('new-password')) return true;
        if (a.includes('current-password')) return false;
        const all = passwordsIn(scope(field));
        if (all.length >= 2) return all.indexOf(field) > 0 || /new|confirm|repeat|again|retype/.test(attrs(field));
        return /new.?pass|create|confirm|signup|sign.?up|register/.test(attrs(field));
      };
      // The username for a password field: the visible text input just before it in its form.
      const usernameFor = (field) => {
        const root = scope(field);
        const inputs = [...root.querySelectorAll('input')].filter(visible);
        const named = inputs.find((el) => isTextInput(el) && ac(el).includes('username'));
        if (named) return named;
        let candidate = null;
        for (const el of inputs) {
          if (el === field) break;
          if (isTextInput(el) && !isCodeField(el) && !/search/.test(attrs(el))) candidate = el;
        }
        return candidate;
      };
      // A text field that's a username on its own (a "username first" sign-in page).
      const isLoneUsername = (el) => {
        if (!isTextInput(el) || !visible(el) || isCodeField(el)) return false;
        if (/search/.test(attrs(el))) return false;
        if (ac(el).includes('username') || (ac(el).includes('email') && !passwordsIn(document).length)) return true;
        return (el.getAttribute('type') || '').toLowerCase() === 'email' && /log.?in|sign.?in|user|account/.test(attrs(el) + ' ' + (scope(el).id || '') + ' ' + location.pathname.toLowerCase());
      };

      // What kind of field this is for autofill, or null.
      const kindOf = (el) => {
        if (!(el instanceof HTMLInputElement) || !visible(el)) return null;
        const type = (el.getAttribute('type') || '').toLowerCase();
        if (type === 'password') return isNewPassword(el) ? 'newPassword' : 'password';
        if (isCodeField(el)) return 'code';
        if (isTextInput(el)) {
          const pw = passwordsIn(scope(el));
          if (pw.some((p) => usernameFor(p) === el)) return pw.some((p) => !isNewPassword(p)) ? 'username' : 'newUsername';
          if (isLoneUsername(el)) return 'username';
        }
        return null;
      };

      // Fields Wisp filled, with the value it put there: focusing one again (the fill itself, or the window
      // coming back after Touch ID) doesn't reopen the menu until the value changes or the user clicks it.
      const autoFilled = new WeakMap();
      // Sets a value the way typing would, so frameworks (React, Vue) see it.
      const setValue = (el, value) => {
        const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
        autoFilled.set(el, value);
        setter.call(el, value);
        el.focus();
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      };

      // `picked`: the arrow keys have chosen a row, so Return fills it; otherwise Return goes to the page.
      let current = null, menuOpen = false, picked = false, lastSent = '';
      const rectOf = (el) => {
        const r = el.getBoundingClientRect();
        return { x: r.left, y: r.top, width: r.width, height: r.height };
      };
      const post = (message) => { try { return handler.postMessage(message); } catch (e) { return Promise.resolve(null); } };

      const onFocus = (el, clicked) => {
        const kind = kindOf(el);
        if (!kind) { if (current) { current = null; menuOpen = false; post({ type: 'blur' }); } return; }
        if (!clicked && autoFilled.has(el) && autoFilled.get(el) === el.value) return;
        current = el;
        const username = kind === 'password' ? usernameFor(el) : null;
        post({ type: 'focus', field: kind, rect: rectOf(el), username: username ? username.value : (kind === 'username' ? el.value : '') })
          .then((reply) => { if (current === el) { menuOpen = !!(reply && reply.menu); picked = false; } }).catch(() => {});
      };
      const closeMenu = () => { if (menuOpen) { menuOpen = false; post({ type: 'blur' }); } };
      document.addEventListener('focusin', (e) => onFocus(e.target, false), true);
      document.addEventListener('mousedown', (e) => {
        if (e.target === document.activeElement || autoFilled.has(e.target)) onFocus(e.target, true);
      }, true);
      document.addEventListener('focusout', (e) => {
        if (e.target === current) { current = null; menuOpen = false; post({ type: 'blur' }); }
      }, true);
      window.addEventListener('scroll', () => { if (current) closeMenu(); }, true);
      // Typing in a username field narrows the suggestions (the app filters them and reopens the menu
      // when something fits again); typing a password or a code closes them. Only real typing counts:
      // Wisp's own fills and the page's scripts send untrusted events.
      document.addEventListener('input', (e) => {
        if (e.target !== current || !e.isTrusted) return;
        if (kindOf(current) === 'username') onFocus(current, true); else closeMenu();
      }, true);
      // While the menu is open, arrow keys, Return and Escape steer it instead of the page. With it closed,
      // the down arrow opens it again.
      document.addEventListener('keydown', (e) => {
        if (e.target !== current || e.isComposing) return;
        const plain = !e.metaKey && !e.ctrlKey && !e.altKey && !e.shiftKey;
        if (!menuOpen) { if (e.key === 'ArrowDown' && plain) onFocus(current, true); return; }
        const keys = { ArrowDown: 'down', ArrowUp: 'up', Enter: 'enter', Escape: 'escape' };
        const key = plain ? keys[e.key] : null;
        if (!key) return;
        // Return with no row chosen sends the form as usual.
        if (key === 'enter' && !picked) { closeMenu(); return; }
        e.preventDefault(); e.stopImmediatePropagation();
        if (key === 'up' || key === 'down') picked = true;
        if (key === 'escape' || key === 'enter') menuOpen = false;
        post({ type: 'key', key });
      }, true);

      // Offer to save after a sign-in or sign-up is sent.
      const capture = (root) => {
        const fields = passwordsIn(root).filter((f) => f.value);
        if (!fields.length) return;
        const fresh = fields.filter(isNewPassword);
        const password = (fresh.length ? fresh[fresh.length - 1] : fields[0]).value;
        const user = usernameFor(fields[0]);
        const username = user ? user.value : '';
        const key = username + '\u0000' + password;
        if (key === lastSent) return;
        lastSent = key;
        post({ type: 'submit', username, password, isNew: fresh.length > 0 });
      };
      document.addEventListener('submit', (e) => capture(e.target), true);
      document.addEventListener('click', (e) => {
        const button = e.target.closest && e.target.closest('button, input[type=submit], input[type=image], [role=button]');
        if (!button) return;
        const type = (button.getAttribute('type') || '').toLowerCase();
        if (type === 'reset') return;
        const sends = type === 'submit' || type === 'image' || (type === '' && button.tagName === 'BUTTON' && !!button.form);
        const label = (button.textContent || '') + ' ' + (button.value || '') + ' ' + attrs(button);
        if (!sends && !/log.?in|sign.?in|continue|next|submit|save|create|register|sign.?up|update|change/i.test(label)) return;
        capture(scope(button));
      }, true);
      document.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' && !menuOpen && e.target instanceof HTMLInputElement && (e.target.type === 'password' || kindOf(e.target))) capture(scope(e.target));
      }, true);

      window.__wispPasswords = {
        fill(username, password) {
          const field = current && current.isConnected ? current : document.activeElement;
          let pw = null, user = null;
          if (field instanceof HTMLInputElement && field.type === 'password') { pw = field; user = usernameFor(field); }
          else if (field instanceof HTMLInputElement) {
            user = field;
            pw = passwordsIn(scope(field)).find((p) => !isNewPassword(p) && usernameFor(p) === field) || null;
          }
          if (!pw && !user) {
            pw = passwordsIn(document).find((p) => !isNewPassword(p)) || null;
            user = pw ? usernameFor(pw) : null;
          }
          let filled = false;
          if (user && username !== null && username !== undefined) { setValue(user, username); filled = true; }
          if (pw && password !== null && password !== undefined) { setValue(pw, password); filled = true; }
          menuOpen = false;
          return filled;
        },
        fillNew(password) {
          const field = current && current.isConnected ? current : document.activeElement;
          const root = field instanceof HTMLInputElement ? scope(field) : document;
          const targets = passwordsIn(root).filter(isNewPassword);
          if (!targets.length && field instanceof HTMLInputElement && field.type === 'password') targets.push(field);
          targets.forEach((el) => setValue(el, password));
          menuOpen = false;
          return targets.length > 0;
        },
        fillCode(code) {
          const field = current && current.isConnected && isCodeField(current) ? current
            : [...document.querySelectorAll('input')].find(isCodeField);
          if (!field) return false;
          setValue(field, code);
          menuOpen = false;
          return true;
        },
        menuClosed() { menuOpen = false; },
      };
      if (document.activeElement && document.activeElement !== document.body) onFocus(document.activeElement);
    })();
    """#
}
