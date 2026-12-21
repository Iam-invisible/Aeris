import SwiftUI
import WebKit

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var text = ""
    @State private var error = false
    @State private var bySite = true
    @State private var file: URL?

    var body: some View {
        VStack {
            Picker("Notes", selection: $bySite) {
                Text("This site").tag(true)
                Text("Scratchpad").tag(false)
            }.pickerStyle(.segmented).labelsHidden()
            TextEditor(text: Binding(get: { text }, set: { value in
                text = value
                guard let file else { return }
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                    try value.write(to: file, atomically: true, encoding: .utf8)
                    error = false
                } catch { self.error = true }
            })).font(.body)
            if error { Text("Couldn’t save this note.").foregroundStyle(.red) }
        }.task(id: bySite) {
            let key = bySite ? "site-" + (page?.url?.host ?? "new") : "scratch"
            file = directory.appending(component: key + ".txt")
            text = (try? String(contentsOf: file!, encoding: .utf8)) ?? ""
        }
    }
}
