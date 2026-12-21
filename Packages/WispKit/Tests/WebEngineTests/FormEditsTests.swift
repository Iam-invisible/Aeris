import Testing
import WebKit
import WebEngine

@MainActor
@Suite("Destructive tab changes", .serialized)
struct FormEditsTests {
    @Test func defaultsEditsAndReset() async throws {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: config)
        web.loadHTMLString("""
            <form><input value='initial'><input type='password'><input type='checkbox'>
            <select><option>A</option><option>B</option></select><textarea></textarea>
            <input type='range'><input type='color'><input type='search'><input type='radio'></form>
            <section contenteditable></section><iframe srcdoc='<textarea></textarea>'></iframe>
            """, baseURL: URL(string: "https://form.test/"))
        for _ in 0..<200 where web.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        for edit in ["f[0].value=''", "f[1].value='example'", "f[2].checked=true", "f[3].selectedIndex=1",
                     "f[4].value='draft'", "f[5].value=90", "f[6].value='#eeeeee'", "f[7].value='a'",
                     "f[8].checked=true", "document.querySelector('iframe').contentDocument.querySelector('textarea').value='a'",
                     "document.querySelector('section').textContent='draft'"] {
            _ = try await web.evaluateJavaScript("document.forms[0].reset()")
            #expect(!(await FormEdits.mayLoseInput(in: web)))
            _ = try await web.evaluateJavaScript("var f = document.forms[0]; \(edit)")
            #expect(await FormEdits.mayLoseInput(in: web), "Missed \(edit)")
            _ = try await web.evaluateJavaScript("document.querySelector('iframe').contentDocument.querySelector('textarea').value=''")
        }
    }
}
