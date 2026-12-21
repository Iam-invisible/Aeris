import BrowserCore
import Foundation

/// Builds the HTML Reader shows: the article in a clean, readable layout. It carries a Content Security
/// Policy that blocks scripts, frames and plugins, on top of the reader web view having JavaScript off.
public enum ReaderPage {
    public static func html(for article: ReaderArticle, style: ReaderStyle) -> String {
        let lang = article.lang.map { " lang=\"\(escape($0))\"" } ?? ""
        let dir = article.dir.map { " dir=\"\(escape($0))\"" } ?? ""
        var meta: [String] = []
        if let byline = article.byline?.trimmingCharacters(in: .whitespacesAndNewlines), !byline.isEmpty {
            meta.append(escape(byline))
        }
        if let site = article.siteName?.trimmingCharacters(in: .whitespacesAndNewlines), !site.isEmpty {
            meta.append(escape(site))
        }
        meta.append(article.readingTime)
        return """
        <!doctype html>
        <html\(lang)\(dir) \(attributes(for: style))>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src * data: blob:; media-src *; style-src 'unsafe-inline'; font-src * data:">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(article.title))</title>
        <style>\(css)</style>
        </head>
        <body>
        <article>
        <header>
        <h1 class="reader-title">\(escape(article.title))</h1>
        <p class="reader-meta">\(meta.joined(separator: " · "))</p>
        </header>
        <aside id="reader-summary" hidden><p class="label">Summary</p><div class="body"></div></aside>
        \(article.content)
        </article>
        </body>
        </html>
        """
    }

    /// The `<html>` attributes that pick the theme, font and size; also used to restyle without reloading.
    public static func attributes(for style: ReaderStyle) -> String {
        "data-theme=\"\(style.theme.rawValue)\" data-font=\"\(style.font.rawValue)\" style=\"--size: \(style.textSize)px\""
    }

    /// JavaScript the app runs to switch style in place (keeps the reading position).
    public static func restyleScript(for style: ReaderStyle) -> String {
        """
        (() => { const e = document.documentElement;
          // Keep the reading position: the text reflows, so restore the same fraction of the page.
          const range = e.scrollHeight - innerHeight, at = range > 0 ? scrollY / range : 0;
          e.dataset.theme = "\(style.theme.rawValue)"; e.dataset.font = "\(style.font.rawValue)";
          e.style.setProperty("--size", "\(style.textSize)px");
          scrollTo(0, at * (e.scrollHeight - innerHeight)); })();
        """
    }

    /// JavaScript the app runs to show, update or hide the summary card. A finished summary is laid out like the
    /// assistant panel's answers (`ReaderSummaryHTML`: lists, headings, quotes, code), with every bit of its text
    /// escaped so nothing the model writes is read as HTML; other states are set as plain text. With `animated`,
    /// the words breeze in one after another (fading in while drifting from the left and sharpening), like
    /// `BreezeText`.
    public static func summaryScript(for summary: ReaderSummary?, animated: Bool = false) -> String {
        let (state, text): (String, String) = switch summary {
        case nil: ("hidden", "")
        case .loading: ("loading", "Summarizing…")
        case .text(let text): ("done", text.trimmingCharacters(in: .whitespacesAndNewlines))
        case .failed(let message): ("failed", message)
        }
        func json(_ value: String) -> String {
            (try? String(data: JSONEncoder().encode(value), encoding: .utf8)) ?? "\"\""
        }
        let laidOut = state == "done"
        let still = json(laidOut ? ReaderSummaryHTML.html(for: text, animated: false) : text)
        let moving = json(laidOut && animated ? ReaderSummaryHTML.html(for: text, animated: true) : "")
        return """
        (() => { const card = document.getElementById("reader-summary"); if (!card) return;
          card.hidden = \(state == "hidden"); card.dataset.state = "\(state)";
          const body = card.querySelector(".body");
          if (!\(laidOut)) { body.textContent = \(still); return; }
          const moving = \(moving);
          body.innerHTML = moving && !matchMedia("(prefers-reduced-motion: reduce)").matches ? moving : \(still); })();
        """
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let css = """
    :root { --bg: #fcfcfa; --fg: #1d1d1f; --muted: #6e6e73; --link: #1d1d1f; --rule: rgba(0,0,0,.12); color-scheme: light; }
    :root[data-theme="sepia"] { --bg: #f7efe0; --fg: #4a3423; --muted: #8a6f55; --link: #9a5a1c; --rule: rgba(74,52,35,.18); }
    :root[data-theme="dark"] { --bg: #1c1c1e; --fg: #e5e5e7; --muted: #98989d; --link: #e5e5e7; --rule: rgba(255,255,255,.14); color-scheme: dark; }
    @media (prefers-color-scheme: dark) {
      :root[data-theme="automatic"] { --bg: #1c1c1e; --fg: #e5e5e7; --muted: #98989d; --link: #e5e5e7; --rule: rgba(255,255,255,.14); color-scheme: dark; }
    }
    html { background: var(--bg); color: var(--fg); font-size: var(--size, 20px);
      font-family: "New York", ui-serif, Georgia, serif; -webkit-text-size-adjust: none; }
    html[data-font="sansSerif"] { font-family: -apple-system, system-ui, "Helvetica Neue", sans-serif; }
    body { margin: 0; padding: 72px 28px 96px; line-height: 1.6; -webkit-font-smoothing: antialiased; }
    article { max-width: 34em; margin: 0 auto; overflow-wrap: break-word; }
    h1.reader-title { font-size: 1.85em; line-height: 1.2; margin: 0 0 .35em; font-weight: 700; }
    .reader-meta { color: var(--muted); font-size: .8em; margin: 0 0 2em; font-family: -apple-system, system-ui, sans-serif; }
    h2, h3, h4 { line-height: 1.3; margin: 1.6em 0 .5em; }
    p, ul, ol, blockquote, figure, pre, table { margin: 0 0 1.1em; }
    a { color: var(--link); text-decoration: underline; text-decoration-color: var(--rule); text-underline-offset: .18em; } a:hover { text-decoration-color: currentColor; }
    img, video, svg, picture { max-width: 100%; height: auto; border-radius: 6px; }
    figure { margin-left: 0; margin-right: 0; } figcaption { color: var(--muted); font-size: .8em; margin-top: .4em; }
    blockquote { border-left: 3px solid var(--rule); margin-left: 0; padding-left: 1em; color: var(--muted); }
    pre, code { font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: .85em; }
    pre { overflow-x: auto; padding: .8em 1em; background: var(--rule); border-radius: 8px; }
    table { border-collapse: collapse; display: block; overflow-x: auto; font-size: .9em; }
    td, th { border: 1px solid var(--rule); padding: .35em .6em; }
    hr { border: 0; border-top: 1px solid var(--rule); margin: 2em 0; }
    #reader-summary { margin: -0.6em 0 2em; padding: .8em 1em; border-radius: 10px; background: var(--rule);
      font-family: -apple-system, system-ui, sans-serif; font-size: .8em; line-height: 1.5; }
    #reader-summary .label { margin: 0 0 .3em; color: var(--muted); font-weight: 600; font-size: .85em; }
    #reader-summary .body p { margin: 0 0 .55em; }
    #reader-summary .body > :last-child { margin-bottom: 0; }
    /* The assistant thinking (like the app's WispThinking): wind lines with gusts, and a light sweeping the text. */
    #reader-summary[data-state="loading"] .label::after { content: ""; display: inline-block; width: 1.9em; height: 1em;
      margin-left: .45em; vertical-align: -0.2em; background: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 26 14' fill='none' stroke-linecap='round' stroke-width='1.6'%3E%3Cg stroke='rgba(128,128,128,.28)'%3E%3Cpath d='M4 4.5C10 0 16 7 25 2'/%3E%3Cpath d='M1 8.5C10 4 16 11 25 6'/%3E%3Cpath d='M7 12.5C12 8 17 15 23 10'/%3E%3C/g%3E%3Cg stroke='rgba(128,128,128,.95)' stroke-dasharray='9 60' stroke-dashoffset='9'%3E%3Cpath d='M4 4.5C10 0 16 7 25 2'%3E%3Canimate attributeName='stroke-dashoffset' from='9' to='-30' dur='1.3s' begin='0s' repeatCount='indefinite'/%3E%3C/path%3E%3Cpath d='M1 8.5C10 4 16 11 25 6'%3E%3Canimate attributeName='stroke-dashoffset' from='9' to='-30' dur='1.3s' begin='0.35s' repeatCount='indefinite'/%3E%3C/path%3E%3Cpath d='M7 12.5C12 8 17 15 23 10'%3E%3Canimate attributeName='stroke-dashoffset' from='9' to='-30' dur='1.3s' begin='0.7s' repeatCount='indefinite'/%3E%3C/path%3E%3C/g%3E%3C/svg%3E") center / contain no-repeat; }
    #reader-summary[data-state="loading"] .body { color: transparent; -webkit-background-clip: text; background-clip: text;
      background-image: linear-gradient(90deg, var(--muted) 0%, var(--muted) 35%, var(--fg) 50%, var(--muted) 65%, var(--muted) 100%);
      background-size: 300% 100%; animation: wisp-shimmer 1.8s linear infinite; }
    @keyframes wisp-shimmer { from { background-position: 100% 0; } to { background-position: 0% 0; } }
    @media (prefers-reduced-motion: reduce) {
      #reader-summary[data-state="loading"] .label::after { background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 26 14' fill='none' stroke-linecap='round' stroke-width='1.6'%3E%3Cg stroke='rgba(128,128,128,.55)'%3E%3Cpath d='M4 4.5C10 0 16 7 25 2'/%3E%3Cpath d='M1 8.5C10 4 16 11 25 6'/%3E%3Cpath d='M7 12.5C12 8 17 15 23 10'/%3E%3C/g%3E%3C/svg%3E"); }
      #reader-summary[data-state="loading"] .body { animation: none; background-position: 50% 0; }
    }
    #reader-summary .body h4 { margin: .8em 0 .25em; font-size: 1em; font-weight: 600; }
    #reader-summary .body > h4:first-child { margin-top: 0; }
    #reader-summary .body ul, #reader-summary .body ol { margin: .2em 0 .55em; padding-left: 1.25em; }
    #reader-summary .body li { margin: .2em 0; padding-left: .15em; }
    #reader-summary .body li.sub { margin-left: 1.1em; list-style-type: circle; }
    #reader-summary .body li::marker { color: var(--muted); }
    #reader-summary .body blockquote { margin: .4em 0 .55em; padding-left: .8em; border-left: 2px solid var(--rule);
      color: var(--muted); }
    #reader-summary .body code { font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: .9em;
      background: var(--rule); padding: .05em .3em; border-radius: 4px; }
    #reader-summary .body pre { margin: .4em 0 .55em; background: var(--rule); }
    #reader-summary .body pre code { background: none; padding: 0; }
    #reader-summary .body hr { margin: .7em 0; }
    #reader-summary .breeze { display: inline-block; animation: breeze .75s cubic-bezier(.2,.7,.2,1) both; }
    #reader-summary .breeze-block { animation: breeze .75s cubic-bezier(.2,.7,.2,1) both; }
    @keyframes breeze { from { opacity: 0; transform: translate(-6px, 1.5px); filter: blur(3px); }
                        to { opacity: 1; transform: none; filter: none; } }
    #reader-summary[data-state="loading"] .body, #reader-summary[data-state="failed"] .body { color: var(--muted); }
    """
}
