import Foundation

/// Scriptlets that edit what a page receives (fetch and XHR bodies, JSON, inline scripts) or sends, plus the
/// trusted ones YouTube's rules need.
///
/// Why: YouTube sends its ads from the same servers and in the same JSON as the video, so request blocking
/// can't touch them. uBlock Origin's lists remove them by editing that JSON in the page (`adPlacements`,
/// `adSlots`, `playerAds`) as it arrives, both in the first page and in every later fetch/XHR as you move
/// between videos. Like the rest of `ShieldsScriptlets`, this is our own code written from the filter
/// syntax's documented behavior, not uBlock Origin's GPLv3 sources. `trusted-*` ones only come from trusted
/// lists (`FilterListSource.isTrusted`).
extension ShieldsScriptlets {
    static let responseHelpers = #"""
    const realParse = JSON.parse, realStringify = JSON.stringify;
    // Extra "name, value" arguments after a scriptlet's own, like "propsToMatch, /player/".
    const options = (list) => {
      const result = {};
      for (let i = 0; i + 1 < list.length; i += 2) result[String(list[i])] = String(list[i + 1]);
      return result;
    };
    // "/re/flags" keeps its own flags; plain text matches literally, with `flags`.
    const toRegex = (pattern, flags) => {
      pattern = String(pattern ?? '');
      const m = /^\/(.+)\/([dgimsuy]*)$/s.exec(pattern);
      try {
        if (m) return new RegExp(m[1], m[2]);
        return new RegExp(pattern.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), flags);
      } catch (e) { return null; }
    };
    // Lets edit(text) rewrite the body of fetch responses whose request matches `spec`.
    // edit returns the new text, or undefined to leave the response alone.
    const editFetchText = (spec, edit) => {
      const test = requestMatcher(spec);
      if (typeof W.fetch !== 'function' || !W.Response) return;
      wrap(W, 'fetch', (target, self, args) => {
        const pending = Reflect.apply(target, self, args);
        let details;
        try { details = fetchDetails(args); } catch (e) { return pending; }
        if (!test(details)) return pending;
        return pending.then((response) => {
          let body;
          try { body = response.clone().text(); } catch (e) { return response; }
          return body.then((text) => {
            const changed = edit(text);
            if (changed === undefined || changed === text) return response;
            const edited = new Response(changed, { status: response.status, statusText: response.statusText,
                                                   headers: response.headers });
            for (const key of ['url', 'type', 'redirected']) defineProperty(edited, key, { value: response[key] });
            return edited;
          }).catch(() => response);
        });
      });
    };
    // The same for XMLHttpRequest: the body is edited once, when the request is done.
    const editXHRText = (spec, edit) => {
      const test = requestMatcher(spec);
      const proto = W.XMLHttpRequest && XMLHttpRequest.prototype;
      if (!proto) return;
      const textGetter = getOwnPropertyDescriptor(proto, 'responseText')?.get;
      const responseGetter = getOwnPropertyDescriptor(proto, 'response')?.get;
      if (!textGetter || !responseGetter) return;
      const watched = new WeakSet(), results = new WeakMap();
      wrap(proto, 'open', (target, self, args) => {
        if (test({ method: String(args[0] || 'GET').toUpperCase(), url: String(args[1]) })) watched.add(self);
        else watched.delete(self);
        results.delete(self);
        return Reflect.apply(target, self, args);
      });
      const edited = (xhr) => {
        if (!watched.has(xhr) || xhr.readyState !== 4) return undefined;
        if (results.has(xhr)) return results.get(xhr);
        let result;
        try {
          const type = xhr.responseType;
          if (type === '' || type === 'text') {
            const text = Reflect.apply(textGetter, xhr, []);
            const changed = edit(text);
            if (changed !== undefined && changed !== text) result = { text: changed, response: changed };
          } else if (type === 'json') {
            const value = Reflect.apply(responseGetter, xhr, []);
            const text = value === null || value === undefined ? undefined : realStringify(value);
            const changed = text === undefined ? undefined : edit(text);
            if (changed !== undefined && changed !== text) {
              let parsed = null;
              try { parsed = realParse(changed); } catch (e) {}
              result = { response: parsed };
            }
          }
        } catch (e) {}
        results.set(xhr, result);
        return result;
      };
      defineProperty(proto, 'responseText', { configurable: true, enumerable: true, get() {
        const result = edited(this);
        return result && 'text' in result ? result.text : Reflect.apply(textGetter, this, []);
      } });
      defineProperty(proto, 'response', { configurable: true, enumerable: true, get() {
        const result = edited(this);
        return result ? result.response : Reflect.apply(responseGetter, this, []);
      } });
    };
    // Turns edit(data) (true when it changed something) into a text editor for JSON bodies.
    const jsonTextEditor = (edit) => (text) => {
      const prefix = /^\)\]\}'?\s*/.exec(text)?.[0] ?? ''; // some APIs start JSON with )]}' so it can't run as script
      let data;
      try { data = realParse(text.slice(prefix.length)); } catch (e) { return undefined; }
      return edit(data) ? prefix + realStringify(data) : undefined;
    };
    // json-prune paths: "a.b" removes b, "[]"/"*" is any key, "a.[-].b" removes every item of a that has b.
    // Only prunes when every `required` path exists. Returns true when something was removed.
    const jsonPruner = (remove, required) => {
      const split = (text) => String(text || '').split(/\s+/).filter(Boolean).map((p) => p.split('.'));
      const paths = split(remove), needed = split(required);
      const isAny = (head) => head === '[]' || head === '[-]' || head === '*';
      const has = (obj, parts) => {
        if (!parts.length) return true;
        if (!isObject(obj)) return false;
        const [head, ...rest] = parts;
        if (isAny(head)) return Object.keys(obj).some((k) => has(obj[k], rest));
        return head in obj && has(obj[head], rest);
      };
      const prune = (obj, parts) => {
        if (!isObject(obj) || !parts.length) return false;
        const [head, ...rest] = parts;
        let changed = false;
        if (head === '[-]' && rest.length) {
          const keys = Object.keys(obj).filter((k) => has(obj[k], rest));
          if (Array.isArray(obj)) for (const k of keys.reverse()) obj.splice(Number(k), 1);
          else for (const k of keys) delete obj[k];
          return keys.length > 0;
        }
        const keys = isAny(head) ? Object.keys(obj) : (head in obj ? [head] : []);
        for (const k of keys) {
          if (rest.length) { if (prune(obj[k], rest)) changed = true; }
          else { delete obj[k]; changed = true; }
        }
        return changed;
      };
      return (data) => {
        if (!paths.length || !isObject(data) || !needed.every((p) => has(data, p))) return false;
        let changed = false;
        for (const p of paths) if (prune(data, p)) changed = true;
        return changed;
      };
    };
    // A small JSON query editor (uBO's json-edit syntax): ".a.b" children, "..a" any depth, ".*" every child,
    // "[?.path]" keeps nodes where path exists, "[?.path==json]" / "*=" / "^=" / "$=" / "=/re/" compare,
    // "[?!…]" inverts. The query ends with nothing (remove what it found), "=json" or "=repl({regex,
    // replacement})" (set), or "+={…}" (merge). Changes other than removal need `allowChanges` (trusted).
    // Returns edit(root) → changed, with edit.matches(root), or null for a query it doesn't understand.
    const jsonEditor = (query, allowChanges) => {
      const text = String(query || '').trim();
      if (!text) return null;
      const closing = (s, start) => {
        let depth = 0, quote = null;
        for (let j = start; j < s.length; j++) {
          const c = s[j];
          if (quote) { if (c === '\\') j++; else if (c === quote) quote = null; continue; }
          if (c === '"' || c === "'") quote = c;
          else if (c === '[') depth++;
          else if (c === ']' && --depth === 0) return j;
        }
        return -1;
      };
      const literal = (raw) => { try { return { ok: true, value: realParse(raw) }; } catch (e) { return { ok: false }; } };
      const parseFilter = (inner) => {
        const negate = inner.startsWith('!');
        const path = parsePath(negate ? inner.slice(1) : inner);
        if (!path) return null;
        const op = ['==', '!=', '*=', '^=', '$=', '='].find((o) => path.rest.startsWith(o));
        if (!op && path.rest) return null;
        let compare = () => true;
        if (op) {
          const raw = path.rest.slice(op.length);
          if (op === '=' && raw.startsWith('/')) {
            const re = toRegex(raw);
            if (!re) return null;
            compare = (v) => { re.lastIndex = 0; return re.test(typeof v === 'string' ? v : realStringify(v)); };
          } else {
            const parsed = literal(raw);
            const want = parsed.ok ? parsed.value : raw;
            const same = (v) => v === want || (isObject(v) && isObject(want) && realStringify(v) === realStringify(want));
            compare = {
              '==': same, '=': same, '!=': (v) => !same(v),
              '*=': (v) => typeof v === 'string' && v.includes(String(want)),
              '^=': (v) => typeof v === 'string' && v.startsWith(String(want)),
              '$=': (v) => typeof v === 'string' && v.endsWith(String(want)),
            }[op];
          }
        }
        return (value) => {
          const found = select([{ owner: null, key: null, value }], path.steps).some((n) => compare(n.value));
          return found !== negate;
        };
      };
      // Steps until an operator or the end. Returns { steps, rest } or null.
      function parsePath(s) {
        const steps = [];
        let j = 0;
        if (s && s[0] !== '.' && s[0] !== '[') s = '.' + s;
        while (j < s.length) {
          if (s[j] === '.') {
            const deep = s[j + 1] === '.';
            j += deep ? 2 : 1;
            let name;
            if (s[j] === '*' && s[j + 1] !== '=') { name = '*'; j++; }
            else {
              const m = /^[^.[\]=+*^$!<>]+/.exec(s.slice(j));
              if (!m) { if (deep && s[j] === '[') { steps.push({ kind: 'deep', name: '*' }); continue; } return null; }
              name = m[0];
              j += name.length;
            }
            steps.push({ kind: deep ? 'deep' : 'child', name });
          } else if (s[j] === '[') {
            const end = closing(s, j);
            if (end === -1) return null;
            const inner = s.slice(j + 1, end).trim();
            j = end + 1;
            if (inner.startsWith('?')) {
              const test = parseFilter(inner.slice(1));
              if (!test) return null;
              steps.push({ kind: 'filter', test });
            } else if (inner === '' || inner === '*') {
              steps.push({ kind: 'child', name: '*' });
            } else {
              const parsed = literal(inner.replace(/^'(.*)'$/s, '"$1"'));
              if (!parsed.ok || (typeof parsed.value !== 'string' && typeof parsed.value !== 'number')) return null;
              steps.push({ kind: 'child', name: String(parsed.value) });
            }
          } else break;
        }
        return { steps, rest: s.slice(j) };
      }
      function select(nodes, steps) {
        for (const step of steps) {
          const next = [];
          for (const node of nodes) {
            if (step.kind === 'filter') { if (step.test(node.value)) next.push(node); continue; }
            const visit = (value, depth) => {
              if (!isObject(value) || depth > 64) return;
              if (step.kind === 'child' && step.name !== '*') {
                if (Object.prototype.hasOwnProperty.call(value, step.name)) {
                  next.push({ owner: value, key: step.name, value: value[step.name] });
                }
                return;
              }
              for (const key of Object.keys(value)) {
                if (step.name === '*' || key === step.name) next.push({ owner: value, key, value: value[key] });
                if (step.kind === 'deep') visit(value[key], depth + 1);
              }
            };
            visit(node.value, 0);
          }
          nodes = next;
        }
        return nodes;
      }
      const path = parsePath(text);
      if (!path || !path.steps.length) return null;
      const op = path.rest.startsWith('+=') ? '+=' : path.rest.startsWith('=') ? '=' : path.rest === '' ? '' : null;
      if (op === null || (op && !allowChanges)) return null;
      const raw = op ? path.rest.slice(op.length).trim() : '';
      let apply;
      if (op === '') {
        apply = (found) => {
          const byOwner = new Map();
          for (const n of found) if (n.owner) byOwner.set(n.owner, [...(byOwner.get(n.owner) || []), n.key]);
          for (const [owner, keys] of byOwner) {
            if (Array.isArray(owner)) {
              for (const k of [...new Set(keys)].map(Number).sort((a, b) => b - a)) owner.splice(k, 1);
            } else for (const k of keys) delete owner[k];
          }
          return byOwner.size > 0;
        };
      } else if (op === '=' && /^repl\(.*\)$/s.test(raw)) {
        const spec = literal(raw.slice(5, -1));
        if (!spec.ok || !isObject(spec.value) || typeof spec.value.regex !== 'string') return null;
        // JSON reads "\b" as a backspace; in a pattern it means a word boundary.
        const source = spec.value.regex.replace(/\u0008/g, '\\b');
        const m = /^\/(.+)\/([dgimsuy]*)$/s.exec(source);
        let re;
        try { re = m ? new RegExp(m[1], m[2]) : new RegExp(source, String(spec.value.flags || '')); } catch (e) { return null; }
        const by = String(spec.value.replacement ?? '');
        apply = (found) => {
          let changed = false;
          for (const n of found) {
            if (!n.owner || typeof n.value !== 'string') continue;
            const after = n.value.replace(re, by);
            if (after !== n.value) { n.owner[n.key] = after; changed = true; }
          }
          return changed;
        };
      } else {
        const value = literal(raw);
        if (!value.ok) return null;
        const copy = () => realParse(realStringify(value.value));
        apply = op === '+='
          ? (found) => {
            if (!isObject(value.value) || Array.isArray(value.value)) return false;
            let changed = false;
            for (const n of found) {
              if (isObject(n.value) && !Array.isArray(n.value)) { Object.assign(n.value, copy()); changed = true; }
            }
            return changed;
          }
          : (found) => {
            let changed = false;
            for (const n of found) if (n.owner) { n.owner[n.key] = copy(); changed = true; }
            return changed;
          };
      }
      const root = (data) => [{ owner: null, key: null, value: data }];
      const edit = (data) => {
        const found = select(root(data), path.steps);
        return found.length > 0 && apply(found);
      };
      edit.matches = (data) => select(root(data), path.steps).length > 0;
      return edit;
    };
    // The owner object and property name for "a.b.c" (window.a.b and "c"), or null.
    const ownerOf = (chain) => {
      const parts = String(chain || '').split('.');
      const name = parts.pop();
      let owner = W;
      for (const part of parts) { owner = owner == null ? undefined : owner[part]; }
      return isObject(owner) && name ? { owner, name } : null;
    };
    """#

    /// Bodies by canonical name, merged into `library`.
    static let responseLibrary: [String: String] = [
        "json-prune-fetch-response": #"""
        (remove, required, ...extra) => {
          if (!String(remove || '').trim()) return;
          editFetchText(options(extra).propsToMatch, jsonTextEditor(jsonPruner(remove, required)));
        }
        """#,
        "json-prune-xhr-response": #"""
        (remove, required, ...extra) => {
          if (!String(remove || '').trim()) return;
          editXHRText(options(extra).propsToMatch, jsonTextEditor(jsonPruner(remove, required)));
        }
        """#,
        "json-edit-fetch-response": #"""
        (query, ...extra) => {
          const edit = jsonEditor(query, false);
          if (edit) editFetchText(options(extra).propsToMatch, jsonTextEditor(edit));
        }
        """#,
        "trusted-replace-fetch-response": #"""
        (pattern, replacement, spec) => {
          if (!pattern) return;
          const re = pattern === '*' ? /^[\s\S]*$/ : toRegex(pattern, 'gms');
          if (!re) return;
          const by = String(replacement ?? '');
          editFetchText(spec, (text) => text.replace(re, by));
        }
        """#,
        "trusted-replace-xhr-response": #"""
        (pattern, replacement, spec) => {
          if (!pattern) return;
          const re = pattern === '*' ? /^[\s\S]*$/ : toRegex(pattern, 'gms');
          if (!re) return;
          const by = String(replacement ?? '');
          editXHRText(spec, (text) => text.replace(re, by));
        }
        """#,
        "trusted-replace-node-text": #"""
        (nodeName, pattern, replacement, ...extra) => {
          const opts = options(extra);
          const wanted = String(nodeName || '').toLowerCase();
          if (!wanted) return;
          const nameOK = wanted.startsWith('/') ? matcher(nodeName) : (name) => name === wanted;
          const re = pattern ? toRegex(pattern, 'gms') : null;
          const condition = opts.condition ? toRegex(opts.condition, 'ms') : null;
          if ((pattern && !re) || (opts.condition && !condition)) return;
          const by = String(replacement ?? '');
          // sedCount: stop after that many nodes were changed (0 = keep going).
          let left = parseInt(opts.sedCount, 10) || 0, stopped = false;
          const done = new WeakSet();
          const check = (node) => {
            if (stopped || !node || done.has(node) || !nameOK(node.nodeName.toLowerCase())) return;
            const before = node.textContent;
            if (condition) { condition.lastIndex = 0; if (!condition.test(before)) return; }
            if (re) re.lastIndex = 0;
            const after = re ? before.replace(re, by) : by;
            if (after === before) return;
            done.add(node);
            node.textContent = after;
            if (left > 0 && --left === 0) { stopped = true; observer.disconnect(); }
          };
          const handle = (records) => {
            for (const record of records) {
              if (record.type === 'characterData') { check(record.target.parentNode); continue; }
              for (const node of record.addedNodes) {
                check(node);
                if (node.nodeType === 3) check(node.parentNode);
              }
            }
          };
          // Inline scripts are changed as the parser adds them, before they run. WebKit can add a long one in
          // pieces, so while the page is loading its text is checked again as it grows.
          const observer = new MutationObserver(handle);
          observer.observe(document, { childList: true, subtree: true, characterData: true });
          onReady(() => {
            if (stopped) return;
            handle(observer.takeRecords());
            observer.disconnect();
            if (!stopped) observer.observe(document, { childList: true, subtree: true });
          });
        }
        """#,
        "trusted-edit-inbound-object": #"""
        (chain, position, query) => {
          const target = ownerOf(chain), edit = jsonEditor(query, true), index = parseInt(position, 10);
          if (!target || !edit || isNaN(index)) return;
          // Edits a copy, so the page's own object (often shared with later calls) stays as it was.
          wrap(target.owner, target.name, (fn, self, args) => {
            const value = args[index];
            if (isObject(value) && typeof value !== 'function') {
              try {
                if (edit.matches(value)) {
                  const copy = realParse(realStringify(value));
                  edit(copy);
                  args[index] = copy;
                }
              } catch (e) {}
            }
            return Reflect.apply(fn, self, args);
          });
        }
        """#,
        "trusted-prevent-dom-bypass": #"""
        (method, property) => {
          const target = ownerOf(method);
          if (!target) return;
          // A new same-origin frame gets our (already patched) `property`, so the page can't take a clean
          // copy of fetch or JSON.parse from it. With no property, the frame's window is this one.
          const share = (frame) => {
            try {
              const win = frame.contentWindow;
              if (!win) return;
              const href = win.location.href;
              if (href !== 'about:blank' && href !== location.href) return;
              if (!property) { defineProperty(frame, 'contentWindow', { configurable: true, value: W }); return; }
              const parts = String(property).split('.');
              const last = parts.pop();
              let mine = W, theirs = win;
              for (const part of parts) { mine = mine[part]; theirs = theirs[part]; }
              theirs[last] = mine[last];
            } catch (e) {}
          };
          wrap(target.owner, target.name, (fn, self, args) => {
            const result = Reflect.apply(fn, self, args);
            for (const node of args) {
              if (!(node instanceof Element)) continue;
              if ('contentWindow' in node) share(node);
              else for (const frame of node.querySelectorAll('iframe, frame')) share(frame);
            }
            return result;
          });
        }
        """#,
    ]
}
