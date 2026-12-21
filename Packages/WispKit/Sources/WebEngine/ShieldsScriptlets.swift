import BrowserCore
import Foundation
import WebKit

/// Our scriptlet library: small page-world scripts that defuse anti-adblock and ad-recovery code on the
/// sites the filter lists name (`example.com##+js(set-constant, adBlocked, false)`).
///
/// Why here and why our own: they have to run in the page's own JavaScript world before any page script, so
/// they're injected as a document-start user script built per page load from only the scriptlets that page
/// needs (most pages get none). uBlock Origin's scriptlet library is GPLv3, so this is a separate
/// implementation of the documented behavior, not a copy (DECISIONS.md "Scriptlets").
public enum ShieldsScriptlets {
    /// The user script for these calls, or nil when there's nothing to run.
    public static func source(for calls: [ScriptletCall]) -> String? {
        let runnable = calls.filter { library[$0.name] != nil }
        guard !runnable.isEmpty else { return nil }
        var names: [String] = []
        for call in runnable where !names.contains(call.name) { names.append(call.name) }
        let table = names.map { "\(jsString($0)): \(library[$0]!)" }.joined(separator: ",\n")
        let list = runnable.map { call in "[\(jsString(call.name)), [\(call.args.map(jsString).joined(separator: ","))]]" }
        return """
        (() => {
        'use strict';
        \(helpers)
        \(sharedScriptletHelpers)
        \(responseHelpers)
        const scriptlets = {
        \(table)
        };
        for (const [name, args] of [\(list.joined(separator: ","))]) {
          try { scriptlets[name](...args); } catch (e) {}
        }
        })();
        """
    }

    @MainActor
    static func userScript(_ source: String) -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page)
    }

    /// A JavaScript string literal (JSON-escaped).
    private static func jsString(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let array = String(data: data, encoding: .utf8) else { return "\"\"" }
        return String(array.dropFirst().dropLast())
    }

    /// Shared by the scriptlets. Captured natives keep working even if the page replaces them later.
    static let helpers = #"""
    const W = window;
    const defineProperty = Object.defineProperty, getOwnPropertyDescriptor = Object.getOwnPropertyDescriptor;
    const realSetTimeout = W.setTimeout.bind(W);
    const isObject = (v) => (typeof v === 'object' && v !== null) || typeof v === 'function';
    // "text" matches as a substring, "/re/flags" as a regex, "!x" inverts, "" and "*" match everything.
    const matcher = (pattern) => {
      pattern = pattern === undefined ? '' : String(pattern);
      let invert = false;
      if (pattern.startsWith('!')) { invert = true; pattern = pattern.slice(1); }
      let test;
      if (pattern === '' || pattern === '*') test = () => true;
      else {
        const m = /^\/(.+)\/([imsu]*)$/.exec(pattern);
        if (m) {
          let re; try { re = new RegExp(m[1], m[2]); } catch (e) { return () => false; }
          test = (s) => re.test(s);
        } else test = (s) => s.includes(pattern);
      }
      return invert ? (s) => !test(String(s)) : (s) => test(String(s));
    };
    const fail = () => new ReferenceError('Blocked by Shields');
    // Runs onLeaf(owner, property) for "a.b.c", waiting for missing parents to be created.
    const onChain = (chain, onLeaf) => {
      const trap = (owner, path) => {
        const dot = path.indexOf('.');
        if (dot === -1) { onLeaf(owner, path); return; }
        const prop = path.slice(0, dot), rest = path.slice(dot + 1);
        const value = owner[prop];
        if (isObject(value)) { trap(value, rest); return; }
        const d = getOwnPropertyDescriptor(owner, prop);
        if (d && !d.configurable) return;
        // Another chain through the same missing parent ("a.x" and "a.y") may have trapped it already: keep
        // its trap working by passing through to it.
        const previousGet = d && d.get, previousSet = d && d.set;
        let held = value;
        defineProperty(owner, prop, {
          configurable: true, enumerable: true,
          get() { return previousGet ? previousGet.call(this) : held; },
          set(v) {
            if (previousSet) previousSet.call(this, v); else held = v;
            if (isObject(v)) trap(v, rest);
          },
        });
      };
      trap(W, String(chain));
    };
    // Wraps a native function so it still looks native (toString, name, length).
    const wrap = (owner, name, apply) => {
      const original = owner[name];
      if (typeof original !== 'function') return;
      owner[name] = new Proxy(original, { apply: (target, self, args) => apply(target, self, args) });
    };
    const constant = (raw) => {
      const values = { undefined: undefined, false: false, true: true, null: null, '': '', "''": '', emptyStr: '',
        noopFunc: function () {}, trueFunc: () => true, falseFunc: () => false, throwFunc: () => { throw fail(); },
        emptyArr: [], '[]': [], emptyObj: {}, '{}': {}, noopCallbackFunc: () => function () {},
        yes: 'yes', no: 'no', on: 'on', off: 'off', accept: 'accept', accepted: 'accepted', reject: 'reject',
        rejected: 'rejected', allowed: 'allowed', denied: 'denied', ok: 'ok' };
      if (Object.prototype.hasOwnProperty.call(values, raw)) {
        const v = values[raw];
        return { ok: true, value: Array.isArray(v) ? [] : (v && typeof v === 'object' ? {} : v) };
      }
      if (/^-?\d+$/.test(raw) && Math.abs(Number(raw)) <= 0x7FFF) return { ok: true, value: Number(raw) };
      return { ok: false };
    };
    const onReady = (fn) => {
      if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fn, { once: true });
      else fn();
    };
    // Runs fn now, when the page is ready, and (if `keep`) whenever the page changes, at most every 50 ms.
    const watch = (fn, keep) => {
      try { fn(); } catch (e) {}
      onReady(() => {
        try { fn(); } catch (e) {}
        if (!keep) { W.addEventListener('load', () => { try { fn(); } catch (e) {} }, { once: true }); return; }
        let queued = false;
        new MutationObserver(() => {
          if (queued) return;
          queued = true;
          realSetTimeout(() => { queued = false; try { fn(); } catch (e) {} }, 50);
        }).observe(document.documentElement, { childList: true, subtree: true, attributes: true });
      });
    };
    // "url:/ads/ method:POST" or just "/ads/": each key must match the request.
    const requestMatcher = (spec) => {
      spec = String(spec || '').trim();
      if (spec === '' || spec === '*') return () => true;
      const tests = [];
      for (const part of spec.split(/\s+/)) {
        const m = /^(\w+):(.*)$/.exec(part);
        const key = m ? m[1] : 'url', value = m ? m[2] : part;
        tests.push([key, matcher(value)]);
      }
      return (details) => tests.every(([key, test]) => details[key] !== undefined && test(details[key]));
    };
    const responseBody = (kind) => ({ emptyObj: '{}', emptyArr: '[]', true: 'true', false: 'false' }[kind] ?? '');
    // What fetch(input, init) asks for, in requestMatcher's terms.
    const fetchDetails = (args) => {
      const input = args[0], init = args[1] || {};
      const details = {};
      if (input instanceof Request) { details.url = input.url; details.method = input.method; details.mode = input.mode; }
      else details.url = String(input);
      for (const key of ['method', 'mode', 'body', 'credentials', 'cache', 'referrer']) {
        if (init[key] !== undefined) details[key] = String(init[key]);
      }
      if (!details.method) details.method = 'GET';
      return details;
    };
    """#

    /// Scriptlet bodies by canonical name (`ScriptletCall.supportedNames`).
    static let library = coreLibrary.merging(responseLibrary) { first, _ in first }

    private static let coreLibrary: [String: String] = [
        "abort-on-property-read": #"""
        (chain) => onChain(chain, (owner, prop) => {
          const d = getOwnPropertyDescriptor(owner, prop);
          if (d && !d.configurable) return;
          defineProperty(owner, prop, { configurable: true, get() { throw fail(); }, set() {} });
        })
        """#,
        "abort-on-property-write": #"""
        (chain) => onChain(chain, (owner, prop) => {
          const d = getOwnPropertyDescriptor(owner, prop);
          if (d && !d.configurable) return;
          delete owner[prop];
          defineProperty(owner, prop, { configurable: true, get() { return undefined; }, set() { throw fail(); } });
        })
        """#,
        "abort-current-script": #"""
        (chain, needle) => abortWhen(chain, () => {
          const s = document.currentScript;
          return s instanceof HTMLScriptElement && matcher(needle)(s.src || s.textContent);
        })
        """#,
        "abort-current-inline-script": #"""
        (chain, needle) => abortWhen(chain, () => {
          const s = document.currentScript;
          return s instanceof HTMLScriptElement && !s.src && matcher(needle)(s.textContent);
        })
        """#,
        "abort-on-stack-trace": #"""
        (chain, needle) => abortWhen(chain, () => matcher(needle)(new Error().stack || ''))
        """#,
        "addEventListener-defuser": #"""
        (type, handler) => {
          const typeOK = matcher(type), handlerOK = matcher(handler);
          wrap(EventTarget.prototype, 'addEventListener', (target, self, args) => {
            let text = '';
            try { text = typeof args[1] === 'function' ? String(args[1]) : String(args[1] && args[1].handleEvent); } catch (e) {}
            if (typeOK(args[0]) && handlerOK(text)) return undefined;
            return Reflect.apply(target, self, args);
          });
        }
        """#,
        "no-setTimeout-if": #"""
        (needle, delay) => timerDefuser('setTimeout', needle, delay)
        """#,
        "no-setInterval-if": #"""
        (needle, delay) => timerDefuser('setInterval', needle, delay)
        """#,
        "no-requestAnimationFrame-if": #"""
        (needle) => {
          const test = matcher(needle);
          wrap(W, 'requestAnimationFrame', (target, self, args) => {
            if (test(String(args[0]))) args[0] = function () {};
            return Reflect.apply(target, self, args);
          });
        }
        """#,
        "nano-setTimeout-booster": #"""
        (needle, delay, boost) => timerBooster('setTimeout', needle, delay, boost)
        """#,
        "nano-setInterval-booster": #"""
        (needle, delay, boost) => timerBooster('setInterval', needle, delay, boost)
        """#,
        "no-window-open-if": #"""
        (needle) => {
          const test = matcher(needle);
          const decoy = new Proxy(function () {}, {
            get(target, prop) {
              if (prop === 'closed') return false;
              if (prop === Symbol.toPrimitive || prop === 'toString') return () => '[object Window]';
              return decoy;
            },
            apply() { return decoy; },
            set() { return true; },
          });
          wrap(W, 'open', (target, self, args) => test(String(args[0] ?? '')) ? decoy : Reflect.apply(target, self, args));
        }
        """#,
        "set-constant": #"""
        (chain, raw, how) => {
          const parsed = constant(String(raw ?? ''));
          if (!parsed.ok) return;
          let value = parsed.value;
          if (how === 'asFunction') { const v = value; value = function () { return v; }; }
          else if (how === 'asCallback') { const v = value; value = function () { return function () { return v; }; }; }
          else if (how === 'asResolved') value = Promise.resolve(value);
          else if (how === 'asRejected') { value = Promise.reject(value); value.catch(() => {}); }
          onChain(chain, (owner, prop) => {
            const d = getOwnPropertyDescriptor(owner, prop);
            if (d && !d.configurable) return;
            defineProperty(owner, prop, { configurable: true, enumerable: true, get() { return value; }, set() {} });
          });
        }
        """#,
        "noeval": #"""
        () => { wrap(W, 'eval', () => undefined); }
        """#,
        "noeval-if": #"""
        (needle) => {
          const test = matcher(needle);
          wrap(W, 'eval', (target, self, args) => test(String(args[0])) ? undefined : Reflect.apply(target, self, args));
        }
        """#,
        "no-fetch-if": #"""
        (spec, body) => {
          const test = requestMatcher(spec);
          if (typeof W.fetch !== 'function') return;
          wrap(W, 'fetch', (target, self, args) => {
            let details;
            try { details = fetchDetails(args); } catch (e) { return Reflect.apply(target, self, args); }
            if (!test(details)) return Reflect.apply(target, self, args);
            const response = new Response(responseBody(body), { status: 200, statusText: 'OK' });
            defineProperty(response, 'url', { value: details.url });
            defineProperty(response, 'type', { value: 'basic' });
            return Promise.resolve(response);
          });
        }
        """#,
        "no-xhr-if": #"""
        (spec, body) => {
          const test = requestMatcher(spec);
          const proto = XMLHttpRequest.prototype;
          const blocked = new WeakMap();
          wrap(proto, 'open', (target, self, args) => {
            const details = { method: String(args[0] || 'GET').toUpperCase(), url: String(args[1]) };
            if (test(details)) blocked.set(self, details); else blocked.delete(self);
            return Reflect.apply(target, self, args);
          });
          wrap(proto, 'send', (target, self, args) => {
            const details = blocked.get(self);
            if (!details) return Reflect.apply(target, self, args);
            const text = responseBody(body);
            let response = text;
            if (self.responseType === 'json') { try { response = JSON.parse(text || 'null'); } catch (e) { response = null; } }
            for (const [key, value] of Object.entries({ readyState: 4, status: 200, statusText: 'OK', responseText: text,
                                                        response, responseURL: details.url })) {
              defineProperty(self, key, { configurable: true, value });
            }
            realSetTimeout(() => {
              self.dispatchEvent(new Event('readystatechange'));
              for (const type of ['load', 'loadend']) self.dispatchEvent(new ProgressEvent(type));
            }, 1);
          });
        }
        """#,
        "nowebrtc": #"""
        () => {
          const Stub = function () {};
          const noop = function () {};
          Stub.prototype = {
            close: noop, addEventListener: noop, removeEventListener: noop, addIceCandidate: () => Promise.resolve(),
            createDataChannel: () => ({ close: noop, send: noop, addEventListener: noop }),
            createOffer: () => Promise.resolve({}), createAnswer: () => Promise.resolve({}),
            setLocalDescription: () => Promise.resolve(), setRemoteDescription: () => Promise.resolve(),
          };
          for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection']) {
            if (name in W) W[name] = Stub;
          }
        }
        """#,
        "remove-attr": #"""
        (attrs, selector, behavior) => {
          const names = String(attrs || '').split(/\s*\|\s*/).filter(Boolean);
          if (!names.length) return;
          const query = selector || names.map((n) => `[${CSS.escape(n)}]`).join(',');
          watch(() => {
            for (const el of document.querySelectorAll(query)) for (const n of names) el.removeAttribute(n);
          }, String(behavior || '').includes('stay'));
        }
        """#,
        "remove-class": #"""
        (classes, selector, behavior) => {
          const names = String(classes || '').split(/\s*\|\s*/).filter(Boolean);
          if (!names.length) return;
          const query = selector || names.map((n) => `.${CSS.escape(n)}`).join(',');
          watch(() => {
            for (const el of document.querySelectorAll(query)) el.classList.remove(...names);
          }, String(behavior || '').includes('stay'));
        }
        """#,
        "remove-node-text": #"""
        (nodeName, needle) => {
          const wantedName = String(nodeName || '').toLowerCase();
          const nameOK = wantedName.startsWith('/') ? matcher(nodeName) : (n) => wantedName === '' || n === wantedName;
          const textOK = matcher(needle);
          // Emptying a script before it runs stops it; emptying a text node removes the message.
          const check = (node) => {
            if (nameOK(node.nodeName.toLowerCase()) && textOK(node.textContent)) node.textContent = '';
          };
          new MutationObserver((records) => {
            for (const record of records) for (const node of record.addedNodes) check(node);
          }).observe(document, { childList: true, subtree: true });
          onReady(() => {
            const walker = document.createTreeWalker(document.documentElement, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT);
            const found = [];
            for (let node = walker.currentNode; node; node = walker.nextNode()) found.push(node);
            found.forEach(check);
          });
        }
        """#,
        "remove-cookie": #"""
        (needle) => {
          const test = matcher(needle);
          const remove = () => {
            for (const part of document.cookie.split(';')) {
              const name = part.split('=')[0].trim();
              if (!name || !test(name)) continue;
              const host = location.hostname, parent = host.split('.').slice(-2).join('.');
              for (const domain of ['', `; domain=${host}`, `; domain=.${host}`, `; domain=.${parent}`]) {
                for (const path of ['; path=/', '']) document.cookie = `${name}=; max-age=0${domain}${path}`;
              }
            }
          };
          remove();
          onReady(remove);
          W.addEventListener('beforeunload', remove);
          document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') remove(); });
        }
        """#,
        "set-cookie": #"""
        (name, raw, path) => {
          const parsed = constant(String(raw ?? ''));
          if (!name || !parsed.ok || /[;=\s]/.test(name)) return;
          const value = encodeURIComponent(String(parsed.value));
          if (document.cookie.split(';').some((c) => c.trim() === `${name}=${value}`)) return;
          document.cookie = `${name}=${value}${path === 'none' ? '' : `; path=${path || '/'}`}`;
        }
        """#,
        "set-local-storage-item": #"""
        (key, raw) => storageItem(() => W.localStorage, key, raw)
        """#,
        "set-session-storage-item": #"""
        (key, raw) => storageItem(() => W.sessionStorage, key, raw)
        """#,
        "json-prune": #"""
        (remove, required) => {
          if (!String(remove || '').trim()) return;
          const prune = jsonPruner(remove, required);
          const clean = (data) => { try { prune(data); } catch (e) {} return data; };
          wrap(JSON, 'parse', (target, self, args) => clean(Reflect.apply(target, self, args)));
          if (W.Response) wrap(Response.prototype, 'json', (target, self, args) => Reflect.apply(target, self, args).then(clean));
        }
        """#,
        "href-sanitizer": #"""
        (selector, source) => {
          if (!selector) return;
          const pick = (a) => {
            if (!source || source === 'text') return a.textContent.trim();
            if (source.startsWith('?')) { try { return new URL(a.href).searchParams.get(source.slice(1)); } catch (e) { return null; } }
            if (source.startsWith('[') && source.endsWith(']')) return a.getAttribute(source.slice(1, -1));
            return null;
          };
          watch(() => {
            for (const a of document.querySelectorAll(selector)) {
              const value = pick(a);
              if (!value) continue;
              let url; try { url = new URL(value, location.href); } catch (e) { continue; }
              if ((url.protocol === 'https:' || url.protocol === 'http:') && a.href !== url.href) a.setAttribute('href', url.href);
            }
          }, true);
        }
        """#,
        "adblock-defuser": #"""
        () => {
          const noop = function () {};
          const Detector = function () {};
          Detector.prototype = {
            check() { return this; }, clearEvent() {}, emitEvent() { return this; }, setOption() { return this; },
            onDetected() { return this; },
            onNotDetected(fn) { if (typeof fn === 'function') realSetTimeout(fn, 1); return this; },
            on(detected, fn) { if (!detected && typeof fn === 'function') realSetTimeout(fn, 1); return this; },
          };
          const instance = new Detector();
          for (const name of ['FuckAdBlock', 'BlockAdBlock', 'SniffAdBlock']) {
            defineProperty(W, name, { configurable: true, get() { return Detector; }, set: noop });
            const lower = name[0].toLowerCase() + name.slice(1);
            defineProperty(W, lower, { configurable: true, get() { return instance; }, set: noop });
          }
        }
        """#,
        "window.name-defuser": #"""
        () => { if (W === W.top) W.name = ''; }
        """#,
        "disable-newtab-links": #"""
        () => {
          document.addEventListener('click', (event) => {
            const a = event.target && event.target.closest && event.target.closest('a[target]');
            if (a && a.target !== '_self') a.removeAttribute('target');
          }, true);
        }
        """#,
    ]
}

// Helpers used by several scriptlets, appended to the shared helpers.
extension ShieldsScriptlets {
    static let sharedScriptletHelpers = #"""
    const abortWhen = (chain, shouldAbort) => onChain(chain, (owner, prop) => {
      const d = getOwnPropertyDescriptor(owner, prop);
      if (d && !d.configurable) return;
      let value = owner[prop];
      const getter = d && d.get, setter = d && d.set;
      defineProperty(owner, prop, {
        configurable: true,
        get() { if (shouldAbort()) throw fail(); return getter ? getter.call(this) : value; },
        set(v) { if (shouldAbort()) throw fail(); if (setter) setter.call(this, v); else value = v; },
      });
    });
    const timerDefuser = (name, needle, delay) => {
      const test = matcher(needle);
      let delayOK = () => true;
      if (delay !== undefined && delay !== '') {
        const invert = String(delay).startsWith('!'), wanted = parseInt(String(delay).replace('!', ''), 10);
        if (!isNaN(wanted)) delayOK = (d) => ((Number(d) || 0) === wanted) !== invert;
      }
      wrap(W, name, (target, self, args) => {
        if (test(String(args[0])) && delayOK(args[1])) args[0] = function () {};
        return Reflect.apply(target, self, args);
      });
    };
    const timerBooster = (name, needle, delay, boost) => {
      const test = matcher(needle);
      const wanted = delay === '*' ? null : (parseInt(delay, 10) || 1000);
      let factor = parseFloat(boost);
      if (isNaN(factor)) factor = 0.05;
      factor = Math.min(Math.max(factor, 0.001), 50);
      wrap(W, name, (target, self, args) => {
        if (test(String(args[0])) && (wanted === null || (Number(args[1]) || 0) === wanted)) {
          args[1] = (Number(args[1]) || 0) * factor;
        }
        return Reflect.apply(target, self, args);
      });
    };
    const storageItem = (storage, key, raw) => {
      if (!key) return;
      try {
        const store = storage();
        if (raw === '$remove$') {
          // The key can be a /regex/ naming several items.
          if (/^\/.+\/$/.test(key)) {
            const test = matcher(key);
            for (const name of Object.keys(store)) if (test(name)) store.removeItem(name);
          } else store.removeItem(key);
          return;
        }
        const parsed = constant(String(raw ?? ''));
        if (!parsed.ok || isObject(parsed.value)) return;
        if (store.getItem(key) === String(parsed.value)) return;
        store.setItem(key, String(parsed.value));
      } catch (e) {}
    };
    """#
}
