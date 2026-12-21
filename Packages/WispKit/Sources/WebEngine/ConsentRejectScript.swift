import WebKit

/// Declines cookie consent pop-ups: finds a known consent platform's "Reject all" button and clicks it.
///
/// Why: hiding a banner (EasyList Cookie) leaves some pages scroll-locked or asking again on every visit,
/// and doesn't record a "no". Clicking the site's own reject button does. This is our own small rule set for
/// the most common platforms (no bundled library), plus a strict fallback for sites with their own banner
/// (an exact "Reject"-type button in a small cookie box that also offers "Accept"). It only clicks buttons
/// that mean "reject", never "accept", and gives up quietly when it doesn't recognize the pop-up. It runs in its own content world,
/// so the page can't see it, and only while Shields and "Hide and decline cookie banners" are on.
public enum ConsentRejectScript {
    public static let name = "wisp.shields.consent"

    @MainActor
    public static func make() -> WKUserScript {
        // All frames, because some platforms show their pop-up in an iframe; the script returns at once in
        // frames that don't look like a consent dialog.
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: false,
                     in: ShieldsCosmeticScript.world)
    }

    static let source = #"""
    (() => {
      if (window.__wispConsent) return;
      window.__wispConsent = true;
      if (window !== window.top && !/consent|cmp|privacy|gdpr|sp_message|sourcepoint|trustarc|truste|cookie/i.test(location.href)) return;
      const REJECT = /^\s*(reject|decline|deny|disagree|refuse|do not (consent|accept|agree)|i do not accept|continue without (accepting|agreeing)|only (necessary|essential|required)|necessary only|essential only|use necessary|ablehnen|alle ablehnen|nur notwendige|refuser|tout refuser|continuer sans accepter|rifiuta|rechazar|weigeren|afwijzen|odrzuć|recusar|avvisa|afvis|hylkää|odmítnout)/i;
      const label = (el) => (el.innerText || el.textContent || el.getAttribute('aria-label') || el.value || '').trim();
      // name, host element that shows the platform is there, optional shadow root host, reject buttons
      // (text: true means the button's label must also read as a rejection), and an optional two-step
      // flow: open settings, then reject there (or close the panel without saving).
      const rules = [
        { name: 'onetrust', present: '#onetrust-banner-sdk, #onetrust-consent-sdk', reject: ['#onetrust-reject-all-handler', '.ot-pc-refuse-all-handler'],
          settings: '#onetrust-pc-btn-handler', closeSettings: '#close-pc-btn-handler' },
        { name: 'cookiebot', present: '#CybotCookiebotDialog', reject: ['#CybotCookiebotDialogBodyButtonDecline', '#CybotCookiebotDialogBodyLevelButtonLevelOptinDeclineAll'] },
        { name: 'didomi', present: '#didomi-host, #didomi-notice', reject: ['#didomi-notice-disagree-button', '.didomi-continue-without-agreeing'] },
        { name: 'usercentrics', present: '#usercentrics-root', shadow: '#usercentrics-root', reject: ['[data-testid="uc-deny-all-button"]'] },
        { name: 'usercentrics3', present: '#usercentrics-cmp-ui', shadow: '#usercentrics-cmp-ui', reject: ['button#deny', 'button.deny'] },
        { name: 'quantcast', present: '.qc-cmp2-container', reject: ['.qc-cmp2-summary-buttons button', '.qc-cmp2-footer button'], text: true },
        { name: 'trustarc', present: '#truste-consent-track, #truste-consent-content', reject: ['#truste-consent-required'] },
        { name: 'cookieyes', present: '.cky-consent-container', reject: ['.cky-btn-reject'] },
        { name: 'cookielawinfo', present: '#cookie-law-info-bar', reject: ['#cookie_action_close_header_reject', '[data-cli_action="reject"]'] },
        { name: 'complianz', present: '.cmplz-cookiebanner', reject: ['.cmplz-btn.cmplz-deny'] },
        { name: 'osano', present: '.osano-cm-window', reject: ['.osano-cm-denyAll', '.osano-cm-button--type_denyAll'] },
        { name: 'iubenda', present: '#iubenda-cs-banner', reject: ['.iubenda-cs-reject-btn'] },
        { name: 'fundingchoices', present: '.fc-consent-root', reject: ['.fc-cta-do-not-consent'] },
        { name: 'klaro', present: '.klaro', reject: ['.klaro .cn-decline', '.klaro .cm-btn-decline'] },
        { name: 'axeptio', present: '#axeptio_overlay', reject: ['#axeptio_btn_dismiss'] },
        { name: 'consentmanager', present: '#cmpbox', reject: ['.cmpboxbtnno'] },
        { name: 'cookiefirst', present: '[data-cookiefirst-action]', reject: ['[data-cookiefirst-action="reject"]'] },
        { name: 'termly', present: '[data-tid="banner-decline"]', reject: ['[data-tid="banner-decline"]'] },
        { name: 'borlabs', present: '#BorlabsCookieBox', reject: ['#BorlabsCookieBox [data-cookie-refuse]', '#BorlabsCookieBox ._brlbs-refuse-btn a'] },
        { name: 'civic', present: '#ccc', reject: ['#ccc-reject-settings', '#ccc-notify-reject'] },
        { name: 'hubspot', present: '#hs-eu-cookie-confirmation', reject: ['#hs-eu-decline-button'] },
        { name: 'shopify', present: '#shopify-pc__banner', reject: ['#shopify-pc__banner__btn-decline'] },
        { name: 'wix', present: '[data-hook="consent-banner-root"]', reject: ['[data-hook="consent-banner-decline-button"]'] },
        { name: 'sourcepoint', frame: /privacy-mgmt\.com|sourcepoint|sp_message/i, reject: ['.sp_choice_type_13', '.sp_choice_type_REJECT_ALL', 'button'], text: true },
        { name: 'trustarc-frame', frame: /trustarc|truste/i, reject: ['.rejectAll', 'a.call', 'button'], text: true },
        { name: 'google', host: /^consent\.(google\.[a-z.]+|youtube\.com)$/, reject: ['form button', 'button'], text: true },
      ];
      const clicked = new WeakSet();
      const settingsOpened = new Set();
      const done = new Set();
      const find = (rule, root) => {
        for (const selector of rule.reject) {
          for (const el of root.querySelectorAll(selector)) {
            if (clicked.has(el) || el.disabled) continue;
            if (rule.text && !REJECT.test(label(el))) continue;
            return el;
          }
        }
        return null;
      };
      const press = (el) => { clicked.add(el); el.click(); };
      // Sites with their own banner (no known platform): a button that says exactly "Reject" (or similar),
      // inside a small box that talks about cookies and also offers "Accept". All three must hold, so a
      // "Decline" button anywhere else on a page is never touched.
      const EXACT_REJECT = /^(reject|reject all|reject all cookies|reject cookies|reject optional cookies|reject non-essential( cookies)?|decline|decline all|decline cookies|decline optional cookies|deny|deny all|refuse|refuse all|disagree|i disagree|necessary only|necessary cookies only|only necessary|only necessary cookies|essential only|essential cookies only|only essential|only essential cookies|use necessary cookies only|accept only (necessary|essential)( cookies)?|allow only (necessary|essential)( cookies)?|continue without accepting|do not accept|ablehnen|alle ablehnen|nur notwendige( cookies)?|refuser|tout refuser|rifiuta|rifiuta tutto|rechazar|rechazar todo|weigeren|afwijzen|alles afwijzen|odrzuć|recusar|rejeitar|avvisa|afvis|hylkää|odmítnout)$/i;
      const ACCEPT = /^(accept|accept all|accept all cookies|accept cookies|allow|allow all|allow all cookies|allow cookies|agree|i agree|agree to all|agree and close|ok|okay|got it|i understand|i accept|akzeptieren|alle akzeptieren|accepter|tout accepter|accetta|accetta tutto|aceptar|aceptar todo|accepteren|akceptuj|aceitar|godkänn|accepter alle|hyväksy|přijmout)$/i;
      const ABOUT_COOKIES = /cookie|consent|tracking technolog|personal data|datenschutz|cookies|privacy choices/i;
      const short = (el) => (el.textContent || el.getAttribute('aria-label') || el.value || '').replace(/\s+/g, ' ').trim();
      let genericDone = false;
      const genericPass = () => {
        if (genericDone) return;
        for (const button of document.querySelectorAll('button, [role="button"], input[type="button"], input[type="submit"], a')) {
          if (clicked.has(button) || button.disabled) continue;
          const text = short(button);
          if (text.length > 40 || !EXACT_REJECT.test(text)) continue;
          for (let box = button.parentElement, depth = 0; box && box !== document.body && depth < 8; box = box.parentElement, depth++) {
            const boxText = box.textContent || '';
            if (boxText.length > 3000) break;
            const labelled = (box.getAttribute('aria-label') || '') + ' ' + (box.id || '') + ' ' +
              (typeof box.className === 'string' ? box.className : '') + ' ' + [...box.attributes].map((a) => a.name).join(' ');
            if (!ABOUT_COOKIES.test(boxText) && !ABOUT_COOKIES.test(labelled)) continue;
            const offersAccept = [...box.querySelectorAll('button, [role="button"], input[type="button"], input[type="submit"], a')]
              .some((other) => other !== button && ACCEPT.test(short(other)));
            if (!offersAccept) continue;
            press(button);
            genericDone = true;
            return;
          }
        }
      };
      const pass = () => {
        for (const rule of rules) {
          if (done.has(rule.name)) continue;
          if (rule.frame && !rule.frame.test(location.href)) continue;
          if (rule.host && !rule.host.test(location.hostname)) continue;
          if (rule.present && !document.querySelector(rule.present)) continue;
          const root = rule.shadow ? document.querySelector(rule.shadow)?.shadowRoot : document;
          if (!root) continue;
          const button = find(rule, root);
          if (button) { press(button); done.add(rule.name); continue; }
          if (rule.settings && !settingsOpened.has(rule.name)) {
            const settings = root.querySelector(rule.settings);
            if (settings) {
              settingsOpened.add(rule.name);
              press(settings);
              // No "reject all" in the settings panel either: close it without saving anything.
              setTimeout(() => {
                if (done.has(rule.name)) return;
                const close = rule.closeSettings && root.querySelector(rule.closeSettings);
                if (close) press(close);
                done.add(rule.name);
              }, 2500);
            }
          }
        }
        if (!done.size) genericPass();
      };
      // Consent platforms load late, so look again for a while as the page changes, then stop.
      const started = Date.now();
      let queued = false;
      const observer = new MutationObserver(() => {
        if (Date.now() - started > 15000) { observer.disconnect(); return; }
        if (queued) return;
        queued = true;
        setTimeout(() => { queued = false; pass(); }, 250);
      });
      observer.observe(document.documentElement, { childList: true, subtree: true });
      pass();
      for (const delay of [500, 1500, 3000, 6000, 10000]) setTimeout(pass, delay);
    })();
    """#
}
