import BrowserCore
import Foundation

/// Reader's summary card as HTML: the same blocks as the assistant panel (`AnswerBlocks`), so lists, headings,
/// quotes and code look the same in both. Every piece of text is escaped, so nothing the model writes is read
/// as HTML. With `animated`, each word gets the breeze, one after another.
enum ReaderSummaryHTML {
    static func html(for text: String, animated: Bool) -> String {
        var writer = Writer(animated: animated, words: wordCount(text))
        var html = ""
        var openList: String?

        func closeList() {
            if let list = openList { html += "</\(list)>" }
            openList = nil
        }
        func open(_ list: String) {
            guard openList != list else { return }
            closeList()
            html += "<\(list)>"
            openList = list
        }

        for block in AnswerBlocks.parse(text) {
            switch block {
            case .bullet(let item, let depth):
                open("ul")
                html += "<li\(depth > 0 ? " class=\"sub\"" : "")>\(writer.inline(item))</li>"
            case .numbered(let number, let item):
                open("ol")
                html += "<li value=\"\(number)\">\(writer.inline(item))</li>"
            default:
                closeList()
                switch block {
                case .heading(let title): html += "<h4>\(writer.inline(title))</h4>"
                case .paragraph(let body): html += "<p>\(writer.inline(body))</p>"
                case .quote(let body): html += "<blockquote>\(writer.inline(body))</blockquote>"
                case .code(let code):
                    html += "<pre\(animated ? " class=\"breeze-block\"" : "")><code>\(ReaderPage.escape(code))</code></pre>"
                case .divider: html += "<hr>"
                case .bullet, .numbered: break
                }
            }
        }
        closeList()
        return html
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    /// Writes inline text, wrapping each word in a breeze span with its own delay when animated.
    private struct Writer {
        let animated: Bool
        let step: Int
        var index = 0

        init(animated: Bool, words: Int) {
            self.animated = animated
            step = min(32, 1400 / max(words, 1))
        }

        mutating func inline(_ text: String) -> String {
            AnswerBlocks.inlineRuns(text).map { run in
                var body = words(run.text)
                if run.code { body = "<code>\(body)</code>" }
                if run.italic { body = "<em>\(body)</em>" }
                if run.bold { body = "<strong>\(body)</strong>" }
                return body
            }.joined()
        }

        private mutating func words(_ text: String) -> String {
            guard animated else { return ReaderPage.escape(text) }
            var out = ""
            var word = ""
            func flush() {
                guard !word.isEmpty else { return }
                out += "<span class=\"breeze\" style=\"animation-delay:\(index * step)ms\">\(ReaderPage.escape(word))</span>"
                index += 1
                word = ""
            }
            for character in text {
                if character.isWhitespace {
                    flush()
                    out.append(" ")
                } else {
                    word.append(character)
                }
            }
            flush()
            return out
        }
    }
}
